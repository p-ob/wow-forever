# Changelog

All notable changes to **Annalist** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.0.0] - 2026-12-31

### Added

- **Native AddOn Options Panel & Customizable Map Route Colors:** Added an **Annalist** settings panel under WoW's native **Options → AddOns** menu (`/annal options`, minimap menu **Settings...**, or the ledger footer **Settings** button) with toggles for general/trail display, scope/color-mode/time-window/falloff selectors, native color pickers for every map route type (On Foot, Mounted, Swimming, Ghost, Flight Path, Boat/Zeppelin In-Zone, Boat Voyage, Zeppelin Voyage), and moved **Sync from WoW** into the panel's **Data & Actions** section.
- **Overlapping Neighbor-Zone Projection on Zone Maps:** Zone maps (e.g., Tirisfal Glades, Silverpine Forest) now project and bridge overlapping neighboring zones' trails and desire paths into the visible map canvas with clean edge clipping, eliminating border cutoffs where WoW's zone artwork overlaps.
- **Session Survival Across `/reload`:** Session stats, Chronicle entries, streaks, and World Map session trails now automatically persist across `/reload` (while still starting fresh on a new login or `/annal reset`).
- **World Map Trails Time Windows & Auto-Falloff (#535):** Added per-edge recency timestamps (backward-compatible with existing data), a **Time Window** selector (**All / 30d / 7d / Today**) on the World Map controls and `/annal trails`, and optional `/annal trails falloff <days|off>` auto-pruning.
- **World Map Trails & Desire Paths:** Added automatic open-world route recording and World Map overlays combining crisp travel-mode colored session trails (foot, mounted, swimming, ghost, flight path, boat/zeppelin transport) with older-to-newer fade and directional chevrons, compact lifetime desire paths colored by traffic heat or character class across your alts, a separate silver-lavender flight/transport transit layer, and cross-continent boat & zeppelin dashed voyage arcs on the Azeroth world map—complete with continent-map projection, compact on-map **Trails** toggle/scope/color controls, minimap menu toggle, and `/annal trails` commands.

### Fixed

- **City Flight Path Gaps & Cross-Zone Continent Bridging:** Switched trail step thresholds to real world yards (`C_Map.GetMapWorldSize`) so fast flight paths leaving small city maps (Undercity, Stormwind, Ironforge, Orgrimmar) no longer trigger false teleport breaks, and bridged consecutive cross-zone session points on Continent maps for unbroken border transitions.
- **World Map Zone Transition Smoothness:** Eliminated trail redraw jitter on zone transitions and map zooms by immediately hiding stale lines on `OnMapChanged`, coalescing burst canvas/map-change refreshes into a single redraw, updating line thicknesses in place during `OnCanvasScaleChanged`, and avoiding unnecessary trail breaks on same-map subzone changes.
- **Deeds & Milestones (#529):** Added 52 tiered achievements across 13 career lines (Bronze, Silver, Gold, and Mythic wax seals) covering movement, combat, survival, economy, quests, fishing, and crafting, with a dedicated **Deeds** tab, next-tier progress bars, hover unlock dates, automatic Chronicle entries, silent first-run/seeded catch-up, and toggleable unlock toast banners (`/annal toasts`).
- **The Chronicle Tab & `/annal note`:** Added an auto-recorded adventure timeline capturing level-ups, boss kills, Rare/Epic/Legendary loot, dungeon entries, close calls, and deaths (plus a **+ Pen Note** dialog and `/annal note <text>` command for custom entries across Session, Character, and Account scopes).
- **Alts Roster / Leaderboard Tab:** Added a **Roster** tab comparing all tracked characters side-by-side with class-colored names, a **Rank by** metric selector, search filtering, and full career snapshot tooltips on hover.
- **XP & Dungeon Time Tracking:** Added Total XP Earned (with level-up rollover), XP from Quests, Top Zones by XP, Session XP/hr in Chronicle Notes, total Time in Dungeons & Raids, and per-dungeon run + time breakdowns in **Top Dungeons & Raids**.
- Initial **Annalist** addon tracking Session, Character, and Account-Wide career stats across **Movement & Habits** (jumps, distance on foot/mounted/swimming, screenshots, bags/map opened), **Combat & Survival** (kills, elites/rares, bosses, critters, PvP Honorable Kills, kill streaks, resurrections, close calls, consumables), **Economy & Loot** (coin ledger, peak gold, repairs, loot by rarity, vendoring, auctions posted, gear swaps), and **World & Quests** (quests, level splits, dungeons & raids, areas discovered, professions & gathering).
- Automatic first-run seeding from WoW's existing character history (completed quests, `/played` time, PvP Honorable Kills, and available Blizzard Statistics) without affecting session totals, plus `/annal seed` to re-sync anytime.
- Interactive ledger window with **Highlights** KPI cards, dynamic Chronicle Notes (fun facts), top zones/spells/emotes/leveling splits, scope switcher, live search filter, and session reset.
- Draggable minimap button with hover summary and right-click quick menu, plus `/annal` and `/annalist` slash commands.
- Custom **Annalist** addon logo (`assets/logo.png`) and in-game `64×64` icon (`src/icon.tga`).
