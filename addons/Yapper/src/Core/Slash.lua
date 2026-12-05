---@type string, YapperNS
local _, ns = ...

local Timeframes = ns.Timeframes
local Util = ns.Util
local Store = ns.Store
local UI = ns.UI

local function printHelp()
    Util.Print("Commands:")
    print("  |cffffff00/yap|r — Toggle the main Yapper window")
    print("  |cffffff00/yap chat|r — Open Yapper to the Chat tab (channels, DMs & party threads)")
    print("  |cffffff00/yap friends|r — Open Yapper to the Friends tab (friends, requests & ignore list)")
    print("  |cffffff00/yap analytics|r — Open Yapper to the Analytics tab (leaderboards & zones)")
    print("  |cffffff00/yap party|r — Open Yapper Chat directly to the active party's Roster & controls")
    print("  |cffffff00/yap loot|r — Open Yapper Chat directly to the active party's Loot & Rolls tab")
    print("  |cffffff00/yap awards|r — Open Yapper Chat directly to the active party's MVP & Awards tab")
    print("  |cffffff00/yap settings|r — Open the Settings tab inside Yapper")
    print("  |cffffff00/yap minimap|r — Show or hide the minimap button")
    print("  |cffffff00/yap top [session|today|7d|all] [n]|r — Print top N yappers to chat")
    print("  |cffffff00/yap who <name>|r — Show stats, faction/race/class, zones, and recent messages")
    print("  |cffffff00/yap factions [session|today|7d|all]|r — Print Alliance vs Horde chat split")
    print("  |cffffff00/yap zones [session|today|7d|all] [n]|r — Print top active zones from zone channels")
    print("  |cffffff00/yap reset session|r — Reset current session counters")
    print("  |cffffff00/yap reset all confirm|r — Wipe all saved Yapper data")
end

---@param args string
---@param defaultTimeframe YapperTimeframe
---@param defaultLimit integer
---@return YapperTimeframe timeframe, integer limit
local function parseTimeframeAndLimit(args, defaultTimeframe, defaultLimit)
    local timeframe = defaultTimeframe
    local limit = defaultLimit

    for token in args:gmatch("%S+") do
        local lower = token:lower()
        if Timeframes.VALID[lower] then
            timeframe = lower --[[@as YapperTimeframe]]
        else
            local n = tonumber(token)
            if n and n >= 1 then
                limit = math.min(25, math.floor(n))
            end
        end
    end

    return timeframe, limit
end

---@param args string
local function handleTop(args)
    local timeframe, limit = parseTimeframeAndLimit(args, "all", 10)
    local entries, grandTotal = Store.GetLeaderboard(timeframe, nil)
    local label = Timeframes.LABELS[timeframe] or timeframe
    if #entries == 0 then
        Util.Print("No messages recorded for " .. label .. " yet.")
        return
    end

    Util.Print(string.format("Top Yappers (%s — %d total msgs):", label, grandTotal))
    local count = math.min(limit, #entries)
    for i = 1, count do
        local e = entries[i]
        local pct = math.floor(((e.count / math.max(1, grandTotal)) * 100) + 0.5)
        print(string.format("  #%d %s — %d (%d%%)", i, Util.ColorizeName(e.name, e.class), e.count, pct))
    end
end

---@param args string
local function handleFactions(args)
    local timeframe = parseTimeframeAndLimit(args, "all", 10)
    local entries = Store.GetLeaderboard(timeframe, nil)
    local split = Store.ComputeFactionSplit(entries)
    local label = Timeframes.LABELS[timeframe] or timeframe
    local known = split.alliance + split.horde

    if known == 0 then
        Util.Print("No faction data recorded for " .. label .. " yet.")
        return
    end

    local aPct = math.floor(((split.alliance / known) * 100) + 0.5)
    local hPct = 100 - aPct
    Util.Print(string.format(
        "Faction Split (%s): |cff7abfffAlliance %d%% (%d)|r vs |cfff57075Horde %d%% (%d)|r",
        label,
        aPct,
        split.alliance,
        hPct,
        split.horde
    ))
end

---@param args string
local function handleZones(args)
    local timeframe, limit = parseTimeframeAndLimit(args, "all", 10)
    local zones, totalZoneMsgs = Store.GetZonesBreakdown(timeframe)
    local label = Timeframes.LABELS[timeframe] or timeframe

    if #zones == 0 then
        Util.Print("No zone-scoped chat recorded for " .. label .. " yet.")
        return
    end

    Util.Print(string.format("Top Zones (%s — %d zone-channel msgs):", label, totalZoneMsgs))
    local count = math.min(limit, #zones)
    for i = 1, count do
        local z = zones[i]
        local pct = math.floor(((z.count / math.max(1, totalZoneMsgs)) * 100) + 0.5)
        print(string.format("  #%d %s — %d (%d%%)", i, z.name, z.count, pct))
    end
end

---@param query string
local function handleWho(query)
    if not query or query == "" then
        Util.Print("Usage: /yap who <playerName>")
        return
    end

    local key, player = Store.FindPlayer(query)
    if not key or not player then
        Util.Print("No player found matching '" .. query .. "'.")
        return
    end

    local total = player.total or 0
    local avgChars = total > 0 and math.floor(((player.chars or 0) / total) + 0.5) or 0
    Util.Print(string.format(
        "%s (%s) — %d msgs all-time (avg %d chars, last %s)",
        Util.ColorizeName(player.name or key, player.class),
        Util.FormatPlayerSubtitle(player),
        total,
        avgChars,
        Util.FormatRelativeTime(player.lastSeen)
    ))

    local breakdown = Store.GetPlayerChannelBreakdown(key, "all")
    if #breakdown > 0 then
        local parts = {}
        for i = 1, math.min(#breakdown, 5) do
            parts[i] = breakdown[i].name .. ": " .. breakdown[i].count
        end
        print("  Channels: " .. table.concat(parts, ", "))
    end

    local zones = Store.GetPlayerZoneBreakdown(key, "all")
    if #zones > 0 then
        local parts = {}
        for i = 1, math.min(#zones, 5) do
            parts[i] = zones[i].name .. ": " .. zones[i].count
        end
        print("  Zones: " .. table.concat(parts, ", "))
    end

    local msgs = player.messages or {}
    if #msgs > 0 then
        print("  Recent messages:")
        local startIdx = math.max(1, #msgs - 2)
        for i = #msgs, startIdx, -1 do
            local m = msgs[i]
            local chan = Store.GetChannelName(m.c)
            local zone = m.z and Store.GetZoneName(m.z) or nil
            local chanLabel = zone and (chan .. " · " .. zone) or chan
            print(string.format("    [%s] [%s] %s", Util.FormatMessageTimestamp(m.t), chanLabel, tostring(m.m or "")))
        end
    end
end

---@param args string
local function handleReset(args)
    local target, confirm = args:match("^(%S+)%s*(%S*)$")
    target = target and target:lower() or ""
    confirm = confirm and confirm:lower() or ""

    if target == "session" then
        Store.ResetSession()
        UI.Refresh()
        Util.Print("Session counters cleared.")
    elseif target == "all" then
        if confirm == "confirm" then
            Store.ResetAll()
            UI.ResetFilters()
            UI.Refresh()
            if UI.ChatWindow then
                UI.ChatWindow.Refresh()
            end
            Util.Print("All saved Yapper data wiped.")
        else
            Util.Print("This wipes all saved history. Run |cffffff00/yap reset all confirm|r to proceed.")
        end
    else
        Util.Print("Usage: /yap reset session  OR  /yap reset all confirm")
    end
end

---@type table<string, fun(args: string)>
local COMMANDS = {
    show = function() UI.Show() end,
    hide = function() UI.Hide() end,
    chat = function()
        if UI.ChatWindow then
            UI.ChatWindow.Toggle()
        end
    end,
    friends = function()
        if UI.MainWindow and UI.MainWindow.ToggleTab then
            UI.MainWindow.ToggleTab("friends")
        elseif UI.Toggle then
            UI.Toggle()
        end
    end,
    analytics = function()
        if UI.MainWindow and UI.MainWindow.ToggleTab then
            UI.MainWindow.ToggleTab("analytics")
        elseif UI.Toggle then
            UI.Toggle()
        end
    end,
    stats = function()
        if UI.MainWindow and UI.MainWindow.ToggleTab then
            UI.MainWindow.ToggleTab("analytics")
        elseif UI.Toggle then
            UI.Toggle()
        end
    end,
    meter = function()
        if UI.MainWindow and UI.MainWindow.ToggleTab then
            UI.MainWindow.ToggleTab("analytics")
        elseif UI.Toggle then
            UI.Toggle()
        end
    end,
    party = function()
        if UI.ChatWindow and UI.ChatWindow.OpenParty then
            UI.ChatWindow.OpenParty(nil, "roster")
        end
    end,
    loot = function()
        if UI.ChatWindow and UI.ChatWindow.OpenParty then
            UI.ChatWindow.OpenParty(nil, "loot")
        end
    end,
    awards = function()
        if UI.ChatWindow and UI.ChatWindow.OpenParty then
            UI.ChatWindow.OpenParty(nil, "awards")
        end
    end,
    mvp = function()
        if UI.ChatWindow and UI.ChatWindow.OpenParty then
            UI.ChatWindow.OpenParty(nil, "awards")
        end
    end,
    settings = function()
        if UI.SettingsWindow then
            UI.SettingsWindow.Toggle()
        end
    end,
    options = function()
        if UI.SettingsWindow then
            UI.SettingsWindow.Toggle()
        end
    end,
    config = function()
        if UI.SettingsWindow then
            UI.SettingsWindow.Toggle()
        end
    end,
    minimap = function()
        if UI.MinimapButton then
            local shown = UI.MinimapButton.Toggle()
            Util.Print("Minimap button " .. (shown and "shown." or "hidden."))
        end
    end,
    top = handleTop,
    who = handleWho,
    factions = handleFactions,
    faction = handleFactions,
    zones = handleZones,
    zone = handleZones,
    reset = handleReset,
    help = printHelp,
    ["?"] = printHelp,
}

_G["SLASH_YAPPER1"] = "/yap"
_G["SLASH_YAPPER2"] = "/yapper"

SlashCmdList["YAPPER"] = function(msg)
    local trimmed = Util.Trim(msg)
    if trimmed == "" then
        UI.Toggle()
        return
    end

    local cmd, rest = trimmed:match("^(%S+)%s*(.-)$")
    local handler = cmd and COMMANDS[cmd:lower()]
    if handler then
        handler(rest)
    else
        Util.Print("Unknown command '" .. tostring(cmd) .. "'. Type |cffffff00/yap help|r for options.")
    end
end
