---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Util", {
        {
            name = "NormalizePlayer preserves WoW: Forever surnames and compacts realm",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                local key, display = ns.Util.NormalizePlayer("Aria Thornfield-Camelot")
                T.assertEqual(key, "Aria Thornfield-Camelot", "full key")
                T.assertEqual(display, "Aria Thornfield", "display preserves surname")

                local key2, display2 = ns.Util.NormalizePlayer("Borin Ironbrook")
                T.assertEqual(key2, "Borin Ironbrook-Camelot", "appends own realm")
                T.assertEqual(display2, "Borin Ironbrook", "display keeps full name")

                local key3, display3 = ns.Util.NormalizePlayer("Kael Dawn-Twisting Nether")
                T.assertEqual(key3, "Kael Dawn-TwistingNether", "strips spaces in realm")
                T.assertEqual(display3, "Kael Dawn-TwistingNether", "cross-realm display")
            end,
        },
        {
            name = "StripRealm, Trim, and CountWords handle whitespace and edge cases",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                T.assertEqual(ns.Util.StripRealm("Borin Ironbrook-Camelot"), "Borin Ironbrook", "strips realm suffix")
                T.assertEqual(ns.Util.StripRealm("Borin"), "Borin", "leaves bare name unchanged")
                T.assertEqual(ns.Util.Trim("  hello world  "), "hello world", "trims spaces")
                T.assertEqual(ns.Util.Trim(""), "", "empty string stays empty")
                T.assertEqual(ns.Util.CountWords("one two  three"), 3, "counts words")
                T.assertEqual(ns.Util.CountWords("   "), 0, "whitespace has 0 words")
                T.assertEqual(ns.Util.CountWords(""), 0, "empty string has 0 words")
            end,
        },
        {
            name = "ParseChannelInfo keeps real zones and drops shard suffixes",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                local ch1, z1 = ns.Util.ParseChannelInfo("General", "General - The Barrens")
                T.assertEqual(ch1, "General", "general channel")
                T.assertEqual(z1, "The Barrens", "real zone extracted")

                local ch2, z2, sh2 = ns.Util.ParseChannelInfo("World", "World - English 52")
                T.assertEqual(ch2, "World", "world channel")
                T.assertNil(z2, "shard suffix is not a zone")
                T.assertEqual(sh2, "English 52", "World shard suffix captured")
                T.assertEqual(ns.Util.FormatShardLabel(sh2), "Shard · English 52", "named shard formatted")

                local ch3, z3 = ns.Util.ParseChannelInfo("Trade", "Trade - City")
                T.assertEqual(ch3, "Trade", "trade channel")
                T.assertEqual(z3, "Capital City", "City normalized to Capital City")

                -- Internal GetChannelList aliases normalize to CHAT_MSG_CHANNEL display names
                local ch4 = ns.Util.ParseChannelInfo("Services", "Services")
                T.assertEqual(ch4, "Trade (Services)", "Services aliases to Trade (Services)")
                local ch5 = ns.Util.ParseChannelInfo("TradeLocal", "TradeLocal")
                T.assertEqual(ch5, "Trade (Local)", "TradeLocal aliases to Trade (Local)")

                -- Sharded LookingForGroup (e.g. "LookingForGroup 52") strips shard number and aliases to LFG
                local ch6, z6, sh6 = ns.Util.ParseChannelInfo("LookingForGroup 52", "5. LookingForGroup 52")
                T.assertEqual(ch6, "LFG", "LookingForGroup 52 normalizes to LFG")
                T.assertNil(z6, "LFG shard has no zone")
                T.assertEqual(sh6, "52", "LFG shard number captured")
                T.assertEqual(ns.Util.FormatShardLabel(sh6), "Shard 52", "numeric shard formatted")
                local ch7, _, sh7 = ns.Util.ParseChannelInfo("LookingForGroup", "LookingForGroup")
                T.assertEqual(ch7, "LFG", "LookingForGroup aliases to LFG")
                T.assertNil(sh7, "unsharded LFG has nil shard")
                local ch8, _, sh8 = ns.Util.ParseChannelInfo("World 52", "World 52")
                T.assertEqual(ch8, "World", "World 52 strips trailing shard number")
                T.assertEqual(sh8, "52", "World 52 shard captured")
                local ch9, _, sh9 = ns.Util.ParseChannelInfo("myraid2", "myraid2")
                T.assertEqual(ch9, "myraid2", "non-space trailing digits stay intact")
                T.assertNil(sh9, "non-space trailing digits not treated as shard")
            end,
        },
        {
            name = "IsHiddenAddonChannel catches hash sync channels without false positives",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                T.assertTrue(ns.Util.IsHiddenAddonChannel("CKH1L1244289Z1441"), "hash sync channel")
                T.assertTrue(ns.Util.IsHiddenAddonChannel("xtensionxtooltip2"), "known addon channel")
                T.assertFalse(ns.Util.IsHiddenAddonChannel("Trade (Services)"), "Trade (Services)")
                T.assertFalse(ns.Util.IsHiddenAddonChannel("General"), "General")
                T.assertFalse(ns.Util.IsHiddenAddonChannel("LookingForGroup"), "LFG")
                T.assertFalse(ns.Util.IsHiddenAddonChannel("World"), "World")
            end,
        },
        {
            name = "LinkifyURLs wraps URLs while preserving WoW item hyperlinks",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                local input = "WTS |cffa335ee|Hitem:12640::::::::60:::::::|h[Lionheart Helm]|h|r see https://example.com/craft or discord.gg/abc123!"
                local out = ns.Util.LinkifyURLs(input)
                T.assertTrue(out:find("|Hitem:12640", 1, true) ~= nil, "item link preserved")
                T.assertTrue(out:find("|Hsquawkerurl:https://example.com/craft|h", 1, true) ~= nil, "https URL linkified")
                T.assertTrue(out:find("|Hsquawkerurl:https://discord.gg/abc123|h", 1, true) ~= nil, "discord invite linkified")

                -- Full https://discord.gg/... must only be linkified once (no nested |Hsquawkerurl: corruption)
                local discordFull = "Join us at https://discord.gg/example123 or discord.gg/abc123."
                local outDiscord = ns.Util.LinkifyURLs(discordFull)
                local _, linkCount = outDiscord:gsub("|Hsquawkerurl:", "")
                T.assertEqual(linkCount, 2, "exactly two URL hyperlinks created")
                T.assertEqual(
                    outDiscord,
                    "Join us at |Hsquawkerurl:https://discord.gg/example123|h|cff55b7ffhttps://discord.gg/example123|r|h or |Hsquawkerurl:https://discord.gg/abc123|h|cff55b7ffdiscord.gg/abc123|r|h.",
                    "https://discord.gg and bare discord.gg both linkified cleanly"
                )
            end,
        },
        {
            name = "HighlightText highlights case-insensitive matches while skipping WoW escape sequences",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                local plain, matched = ns.Util.HighlightText("LFM Strat UD", "strat")
                T.assertTrue(matched, "matched flag true")
                T.assertTrue(plain:find("|cffffd84dStrat|r", 1, true) ~= nil, "highlighted matching substring preserving case")

                -- Must not corrupt |Hitem:...|h...|h, |cn...:, or |A...|a escape codes
                local linked = "WTS |cnIQ4:|Hitem:12640|h[Lionheart item]|h|r |A:poi-item:14:14|a item"
                local out = ns.Util.HighlightText(linked, "item")
                T.assertTrue(out:find("|cnIQ4:|Hitem:12640|h[Lionheart item]|h|r", 1, true) ~= nil, "named color and full item hyperlink untouched")
                T.assertTrue(out:find("|A:poi-item:14:14|a", 1, true) ~= nil, "atlas escape untouched")
                T.assertTrue(out:find("|cffffd84ditem|r", 1, true) ~= nil, "plain-text occurrence highlighted")

                T.assertEqual(ns.Util.HighlightText("hello", ""), "hello", "empty query returns original")
            end,
        },
        {
            name = "StripChatFormatting removes color, texture, and hyperlink escapes into clean text",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                local raw = "WTS |cffa335ee|Hitem:12640::::::::60:::::::|h[Lionheart Helm]|h|r |TInterface\\Icons\\INV_Misc_Coin_01:14|t 500g || pst"
                local clean = ns.Util.StripChatFormatting(raw)
                T.assertEqual(clean, "WTS [Lionheart Helm]  500g | pst", "plain text preserved cleanly")
                T.assertEqual(ns.Util.StripChatFormatting(nil), "", "nil returns empty string")
            end,
        },
        {
            name = "IsSelfPlayer matches by GUID even when UnitName omits surname",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                local selfGuid = Mock.GetState().playerGuid

                T.assertTrue(ns.Util.IsSelfPlayer("Aria Thornfield-Camelot", { guid = selfGuid }), "GUID match")
                T.assertFalse(ns.Util.IsSelfPlayer("Borin Ironbrook-Camelot", { guid = "Player-1001-0000BBBB" }), "other player")
            end,
        },
        {
            name = "GetFactionFromRace, FormatPlayerSubtitle, and FormatRelativeTime format metadata cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                local now = Mock.GetState().now

                T.assertEqual(ns.Util.GetFactionFromRace("Human"), "Alliance", "Human is Alliance")
                T.assertEqual(ns.Util.GetFactionFromRace("Scourge"), "Horde", "Scourge is Horde")
                T.assertNil(ns.Util.GetFactionFromRace("UnknownRace"), "unknown race returns nil")

                local sub = ns.Util.FormatPlayerSubtitle({
                    faction = "Horde",
                    localizedRace = "Orc",
                    localizedClass = "Hunter",
                    level = 60,
                    guild = "Knights",
                })
                T.assertTrue(sub:find("Orc", 1, true) ~= nil and sub:find("Hunter", 1, true) ~= nil, "subtitle includes race and class")

                T.assertEqual(ns.Util.FormatRelativeTime(now - 10), "10s ago", "under 1m shows seconds")
                T.assertEqual(ns.Util.FormatRelativeTime(now - 180), "3m ago", "minutes formatted")
                T.assertEqual(ns.Util.FormatRelativeTime(now - 7200), "2h ago", "hours formatted")
                T.assertEqual(ns.Util.FormatRelativeTime(now - 172800), "2d ago", "days formatted")
                T.assertEqual(ns.Util.FormatRelativeTime(nil), "unknown", "nil returns unknown")
            end,
        },
        {
            name = "Timestamp formatting respects WoW showTimestamps CVar presets and prior-day dates",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                local now = Mock.GetState().now
                local yesterday = now - 86400

                -- "none" hides chat timestamps in Squawker Chat while keeping historical fallback
                Mock.SetState({ showTimestamps = "none" })
                T.assertNil(ns.Util.GetChatTimestampFormat(), "none returns nil format")
                T.assertEqual(ns.Util.FormatChatTimestampPrefix(now), "", "chat prefix empty when none")
                T.assertEqual(ns.Util.FormatMessageTimestamp(now), date("%H:%M", now), "historical fallback uses 24h")

                -- 12-hour with AM/PM preset ("%I:%M %p ")
                Mock.SetState({ showTimestamps = "%I:%M %p " })
                local expected12 = date("%I:%M %p", now)
                T.assertEqual(ns.Util.FormatChatTimestampPrefix(now), "|cff7c8798[" .. expected12 .. "]|r ", "12h AM/PM today")
                local expectedYesterday12 = date("%m/%d ", yesterday) .. date("%I:%M %p", yesterday)
                T.assertEqual(ns.Util.FormatChatTimestampPrefix(yesterday), "|cff7c8798[" .. expectedYesterday12 .. "]|r ", "12h AM/PM prior day includes mm/dd")

                -- 24-hour with seconds preset ("%H:%M:%S ")
                Mock.SetState({ showTimestamps = "%H:%M:%S " })
                T.assertEqual(ns.Util.FormatMessageTimestamp(now), date("%H:%M:%S", now), "24h with seconds")

                -- Custom bracketed format does not double-wrap brackets
                Mock.SetState({ showTimestamps = "[%H:%M] " })
                T.assertEqual(ns.Util.FormatChatTimestampPrefix(now), "|cff7c8798[" .. date("%H:%M", now) .. "]|r ", "no double brackets")

                -- Explicit Squawker override takes precedence over WoW CVar
                ns.Store.Init()
                Mock.SetState({ showTimestamps = "%H:%M:%S " })
                ns.Store.SetChatTimestampMode("none")
                T.assertNil(ns.Util.GetChatTimestampFormat(), "override none hides timestamps even when WoW enables them")
                T.assertEqual(ns.Util.FormatChatTimestampPrefix(now), "", "chat prefix empty with override none")

                Mock.SetState({ showTimestamps = "none" })
                ns.Store.SetChatTimestampMode("%I:%M %p")
                T.assertEqual(ns.Util.FormatChatTimestampPrefix(now), "|cff7c8798[" .. expected12 .. "]|r ", "explicit override formats even when WoW is none")

                ns.Store.SetChatTimestampMode("wow")
                T.assertNil(ns.Util.GetChatTimestampFormat(), "switching back to wow follows CVar again")
            end,
        },
        {
            name = "FormatGroupChatTag tags Instance/Raid/Raid Warning and leaves Party untagged",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                T.assertEqual(ns.Util.FormatGroupChatTag("Party"), "", "Party untagged")
                T.assertEqual(ns.Util.FormatGroupChatTag(nil), "", "nil untagged")
                T.assertEqual(ns.Util.FormatGroupChatTag("Raid"), "|cffff7f00[Raid]|r ", "Raid tag")
                T.assertEqual(ns.Util.FormatGroupChatTag("Instance"), "|cffff7f00[Instance]|r ", "Instance tag")
                T.assertEqual(ns.Util.FormatGroupChatTag("RaidWarning"), "|cffff4800[Raid Warning]|r ", "Raid Warning tag uses distinct color")
            end,
        },
        {
            name = "ReplaceRaidIcons and FormatChatText convert raid target tokens while skipping hyperlinks and unknown tags",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                local out = ns.Util.ReplaceRaidIcons("Kill {skull} then {rt7} and {Star}, leave {unknown}")
                T.assertTrue(out:find("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t", 1, true) ~= nil, "{skull} -> icon 8")
                T.assertTrue(out:find("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:0|t", 1, true) ~= nil, "{rt7} -> icon 7")
                T.assertTrue(out:find("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t", 1, true) ~= nil, "{Star} -> icon 1")
                T.assertTrue(out:find("{unknown}", 1, true) ~= nil, "unknown brace token left untouched")

                -- Preserves WoW item hyperlinks and URLs containing braces
                local link = "|cffa335ee|Hitem:19019::::::::60:::::::|h[Thunderfury {skull}]|h|r"
                T.assertEqual(ns.Util.ReplaceRaidIcons(link), link, "does not alter tokens inside hyperlinks")

                local combined = ns.Util.FormatChatText("Join https://example.com/{rt1} for {x} raid")
                T.assertTrue(combined:find("|Hsquawkerurl:https://example.com/", 1, true) ~= nil, "URL linkified")
                T.assertTrue(combined:find("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:0|t", 1, true) ~= nil, "{x} -> icon 7")

                -- Supports localized ICON_TAG_LIST fallback
                _G.ICON_TAG_LIST = { totenkopf = 8 }
                T.assertEqual(
                    ns.Util.ReplaceRaidIcons("{Totenkopf}"),
                    "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t",
                    "localized ICON_TAG_LIST tag resolved"
                )
                _G.ICON_TAG_LIST = nil
            end,
        },
        {
            name = "ParseKeywordList, MatchAlertKeyword, and HighlightAlertKeywords enforce word boundaries and skip formatting",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                local kws = ns.Util.ParseKeywordList("BWL, tank, a, tank, lf healer, port")
                T.assertEqual(#kws, 4, "dedupes and drops <2 char tokens")
                T.assertEqual(kws[1], "BWL", "first keyword")
                T.assertEqual(kws[3], "lf healer", "multi-word phrase preserved")

                -- Word boundary prevents false positives (port != support, Aria != Marian)
                T.assertNil(ns.Util.MatchAlertKeyword("Thanks for the support Marian!", kws, "Aria"), "no false substring match")
                T.assertEqual(ns.Util.MatchAlertKeyword("Hey Aria, ready?", kws, "Aria"), "Aria", "matches character mention")
                T.assertEqual(ns.Util.MatchAlertKeyword("LF1M tank for BWL!", kws, "Aria"), "BWL", "matches keyword case-insensitively")
                T.assertEqual(ns.Util.MatchAlertKeyword("Need lf healer for UBRS", kws, nil), "lf healer", "matches multi-word phrase")

                local hl, matched = ns.Util.HighlightAlertKeywords("WTB port to SW", kws, nil, "ffaa33")
                T.assertTrue(matched, "highlighted match")
                T.assertTrue(hl:find("|cff" .. "ffaa33port|r", 1, true) ~= nil, "keyword wrapped in highlight color")

                -- BossEmote and BGAlert group tags
                T.assertEqual(ns.Util.FormatGroupChatTag("BossEmote"), "|cffff9900[Boss]|r ", "BossEmote tag")
                T.assertEqual(ns.Util.FormatGroupChatTag("BGAlert"), "|cff7ec8e3[BG]|r ", "BGAlert tag")
            end,
        },
        {
            name = "ParseSearchQuery and MatchesSearchQuery support positive terms and -word exclusions",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                local pos, exc = ns.Util.ParseSearchQuery("lf tank -boost -GDKP")
                T.assertEqual(pos, "lf tank", "positive query joined")
                T.assertEqual(#exc, 2, "2 exclude terms")
                T.assertEqual(exc[1], "boost", "first exclude lowercased")
                T.assertEqual(exc[2], "gdkp", "second exclude lowercased")

                T.assertTrue(ns.Util.MatchesSearchQuery("lf tank ubrs", pos:lower(), exc), "matches positive without excludes")
                T.assertFalse(ns.Util.MatchesSearchQuery("lf tank bwl gdkp", pos:lower(), exc), "rejects when exclude present")

                local posOnly, excOnly = ns.Util.ParseSearchQuery("-wts")
                T.assertEqual(posOnly, "", "exclude-only has empty positive query")
                T.assertTrue(ns.Util.MatchesSearchQuery("lfm strat ud", "", excOnly), "keeps non-excluded messages")
                T.assertFalse(ns.Util.MatchesSearchQuery("wts linen cloth", "", excOnly), "excludes -wts")
            end,
        },
        {
            name = "SplitChatMessage splits on word boundaries without breaking hyperlinks or UTF-8",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                -- Short message stays intact
                local short = ns.Util.SplitChatMessage("hello world", 255)
                T.assertEqual(#short, 1, "short message stays 1 chunk")
                T.assertEqual(short[1], "hello world", "text unchanged")

                -- Splits cleanly on word boundary
                local words = ns.Util.SplitChatMessage("alpha beta gamma delta epsilon", 16)
                T.assertTrue(#words >= 2, "splits into multiple chunks")
                for i = 1, #words do
                    T.assertTrue(#words[i] <= 16, "chunk " .. i .. " within limit")
                end
                T.assertEqual(table.concat(words, " "), "alpha beta gamma delta epsilon", "no words lost")

                -- Never breaks a WoW item hyperlink across chunks
                local link = "|cffa335ee|Hitem:19019::::::::60:::::::|h[Thunderfury]|h|r"
                local withLink = "WTS awesome sword " .. link .. " whisper me"
                local linkedChunks = ns.Util.SplitChatMessage(withLink, #link + 10)
                local foundWholeLink = false
                for i = 1, #linkedChunks do
                    if linkedChunks[i]:find(link, 1, true) then
                        foundWholeLink = true
                    end
                end
                T.assertTrue(foundWholeLink, "hyperlink kept atomic and intact")

                -- Does not split mid-UTF-8 character (2-byte 'é' = \195\169)
                local utf8Word = string.rep("\195\169", 15) -- 30 bytes
                local utf8Chunks = ns.Util.SplitChatMessage(utf8Word, 21)
                T.assertEqual(#utf8Chunks, 2, "UTF-8 word split into 2 chunks")
                T.assertEqual(#utf8Chunks[1], 20, "backed off before incomplete 2-byte UTF-8 char")
                T.assertEqual(utf8Chunks[1] .. utf8Chunks[2], utf8Word, "UTF-8 bytes preserved")
            end,
        },
        {
            name = "SafeString, SafeBool, SafeNumber, NormalizeClassToken, PushBounded, and CreateDebouncer work cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

                T.assertEqual(ns.Util.SafeString("abc"), "abc", "valid string returned")
                T.assertNil(ns.Util.SafeString(""), "empty string returns nil")
                T.assertNil(ns.Util.SafeString(123), "non-string returns nil")
                T.assertTrue(ns.Util.SafeBool(true), "true stays true")
                T.assertFalse(ns.Util.SafeBool(nil), "nil becomes false")
                T.assertEqual(ns.Util.SafeNumber(42), 42, "valid number returned")
                T.assertNil(ns.Util.SafeNumber("42"), "non-number returns nil")

                T.assertEqual(ns.Util.NormalizeClassToken("warrior"), "WARRIOR", "lowercased class token normalized")
                T.assertEqual(ns.Util.NormalizeClassToken("Death Knight"), "DEATHKNIGHT", "spaced class token normalized")
                T.assertNil(ns.Util.NormalizeClassToken(""), "blank class returns nil")

                local ring = {}
                ns.Util.PushBounded(ring, "a", 2)
                ns.Util.PushBounded(ring, "b", 2)
                ns.Util.PushBounded(ring, "c", 2)
                T.assertEqual(#ring, 2, "PushBounded caps length at 2")
                T.assertEqual(ring[1], "b", "oldest item evicted")
                T.assertEqual(ring[2], "c", "newest item kept")

                local timers = {}
                _G.C_Timer = {
                    After = function(_, cb)
                        table.insert(timers, cb)
                    end,
                }
                local function flushTimers()
                    local q = timers
                    timers = {}
                    for i = 1, #q do
                        q[i]()
                    end
                end

                local calls = 0
                local deb = ns.Util.CreateDebouncer(0.5, function()
                    calls = calls + 1
                end)
                deb.Trigger()
                deb.Trigger()
                T.assertTrue(deb.IsPending(), "debouncer pending after trigger")
                T.assertEqual(calls, 0, "callback deferred until timer fires")
                flushTimers()
                T.assertEqual(calls, 1, "coalesced into single callback execution")
                T.assertFalse(deb.IsPending(), "pending cleared after firing")

                deb.Trigger()
                deb.Cancel()
                flushTimers()
                T.assertEqual(calls, 1, "cancelled debouncer does not fire")
            end,
        },
        {
            name = "PlayUISound plays SFX sounds via SOUNDKIT or fallbackId and respects the uiSounds setting",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local played = {}
                _G.PlaySound = function(soundId, channel)
                    table.insert(played, { id = soundId, channel = channel })
                end
                _G.SOUNDKIT = {
                    IG_CHARACTER_INFO_TAB = 9999,
                }

                T.assertTrue(ns.Util.PlayUISound("tab"), "plays known sound key")
                T.assertEqual(#played, 1, "recorded 1 sound")
                T.assertEqual(played[1].id, 9999, "prefers SOUNDKIT lookup when present")
                T.assertEqual(played[1].channel, "SFX", "plays on SFX channel")

                -- Falls back to numeric ID when key is missing from SOUNDKIT
                T.assertTrue(ns.Util.PlayUISound("select"), "plays sound via fallbackId")
                T.assertEqual(played[2].id, ns.UISounds.select.fallbackId, "uses numeric fallbackId")
                T.assertEqual(played[2].channel, "SFX", "fallback plays on SFX channel")

                -- Unknown or empty keys return false without playing
                T.assertFalse(ns.Util.PlayUISound("nonexistent"), "unknown key ignored")
                T.assertFalse(ns.Util.PlayUISound(""), "empty key ignored")
                T.assertEqual(#played, 2, "no extra sounds played")

                -- Respects Store.GetUISoundsEnabled()
                ns.Store.SetUISoundsEnabled(false)
                T.assertFalse(ns.Util.PlayUISound("open"), "muted when UI sounds disabled")
                T.assertEqual(#played, 2, "no sound played while muted")

                ns.Store.SetUISoundsEnabled(true)
                T.assertTrue(ns.Util.PlayUISound("open"), "plays again once re-enabled")
                T.assertEqual(#played, 3, "sound played after re-enabling")

                _G.PlaySound = nil
                _G.SOUNDKIT = nil
            end,
        },
        {
            name = "ExpandChatTokens expands %t/%f/%n outside hyperlinks and guards 12.0 secret values",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ---@type string?
                local targetName = "Defias Pillager"
                ---@type string?
                local focusName = "Edwin VanCleef"
                local secretTarget = false
                _G.UnitName = function(unit)
                    if unit == "target" then
                        return secretTarget and "__SECRET__" or targetName
                    elseif unit == "focus" then
                        return focusName
                    end
                    return nil
                end
                _G.issecretvalue = function(v)
                    return v == "__SECRET__"
                end

                T.assertEqual(ns.Util.ExpandChatTokens("sheep %t!"), "sheep Defias Pillager!", "expands %t with trailing punctuation")
                T.assertEqual(ns.Util.ExpandChatTokens("(%T) and %n"), "(Defias Pillager) and Defias Pillager", "expands %T and %n")
                T.assertEqual(ns.Util.ExpandChatTokens("kick %f now (%F)"), "kick Edwin VanCleef now (Edwin VanCleef)", "expands %f and %F")

                -- Word boundaries, escaped %%, and hyperlinks are untouched
                T.assertEqual(ns.Util.ExpandChatTokens("100%t %test %for %%t"), "100%t %test %for %%t", "skips non-boundary and escaped tokens")
                local link = "|cff71d5ff|Hspell:118:0|h[Polymorph %t]|h|r on %t"
                T.assertEqual(
                    ns.Util.ExpandChatTokens(link),
                    "|cff71d5ff|Hspell:118:0|h[Polymorph %t]|h|r on Defias Pillager",
                    "skips %t inside WoW hyperlinks while expanding outside"
                )

                -- Missing target/focus falls back to <no target>/<no focus>
                targetName = nil
                focusName = nil
                T.assertEqual(ns.Util.ExpandChatTokens("%t / %f"), "<no target> / <no focus>", "falls back when target/focus missing")

                -- Secret unit name preserves literal token instead of erroring
                secretTarget = true
                T.assertEqual(ns.Util.ExpandChatTokens("kill %t"), "kill %t", "preserves literal %t when UnitName is secret")

                _G.issecretvalue = nil
            end,
        },
    })
end
