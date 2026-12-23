# Changelog

All notable changes to **Harvester** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed
- Disabled Harvester proximity alerts, live soft-interact callouts/chimes, and proximity visit tracking while the player is flying (`UnitOnTaxi`, `IsFlying`, or lacking full control) or a ghost, dismissing any active proximity ring or soft-interact banner on transition and delaying the background proximity ticker briefly after `PLAYER_ENTERING_WORLD` so mid-flight `/reload`s cannot fire stale pings.
- Set `SoftTargetIconInteract = 0` while Gather Vision is enabled (restoring the player's previous value on disable/logout) so distant NPCs do not show extra chat-bubble/hearthstone soft-interact icons while `SoftTargetIconGameObject = 1` keeps gathering nodes highlighted.
- Disabled Harvester proximity alerts and proximity visit tracking while the player is a ghost (corpse-running after death), dismissing any active proximity ring and resuming automatically upon resurrecting.
- Tightened the default node deduplication radius from 15 yd to 6 yd (with SavedVariables migration for existing profiles) and matched against the nearest node within range so closely-spaced spawns are recorded as separate nodes (#168).
- Stopped failed harvest attempts (`Requires Mining/Herbalism/Fishing`) from incrementing gather counts or re-broadcasting on repeated clicks; ungathered nodes now display `Gathered: 0` until actually gathered (#169).

### Changed
- Scoped `filterMode` per character in `HarvesterCharDB` (defaulting to `"auto"`, with one-time migration from legacy `HarvesterDB.filterMode`) so manually overriding `/hv filter` on one character does not bleed onto alts, while keeping recorded nodes and HUD settings account-wide (#223).
- Upgraded FarmHUD to hide minimap ground terrain (`C_Minimap.SetDrawGroundTextures(false)`) while active and raise dot opacity (`0.85`) so native yellow tracking dots stand out brightly, restoring the previous setting on disable or logout (#225).
- Added a direction arrow alongside yard distances on current-zone rows (`Ready  336 yd`, `Visited  180 yd`) with a live compass icon toggle in the footer (rotating Heading-Up vs fixed North-Up), and moved the remaining respawn cooldown into the row's hover tooltip.
- Auto-sorted nodes in the player's current zone by proximity (closest spot first, updating live as you move) in the Harvester Node Browser.
- Stopped printing `[Harvester] Recorded <node> at <x, y>.` chat messages when new nodes are recorded automatically.
- Removed the redundant node/zone count summary from the Harvester Node Browser title bar and grouped nodes under collapsible zone headers when viewing **All Zones** (auto-expanding the current zone on open with other zones collapsed by default, and showing coordinates cleanly without repeating the zone name on each row).
- Simplified Harvester Node Browser row titles to spot labels (`Ore Spot`, `Herb Spot`, `Fishing Spot`, `Treasure Spot`) and made rows expandable on click to show each seen resource type and its per-resource gather count.
- Replaced click-row-to-route with per-row route checkboxes that support toggling individual or multiple spots in the same zone into an optimized farming loop.
- Replaced row `x` delete buttons with a red trash-can icon button (`trash.tga`) and removed the redundant footer hint text.
- Migrated Harvester's Node Browser UI (`UI.lua`) to the embedded shared `POBUI` library (`libs/POBUI/`) for theme palette, window chrome, draggable marble header, buttons, dropdowns, and search box (#164).

### Added
- **In-world live node highlight & node-scoped soft-interact nameplate**: Enhanced Gather Vision (`/hv vision`) to anchor a pulsing glow ring, category icon badge, and bouncing downward arrow directly onto the `softinteract` nameplate of nearby harvestable nodes when available, dynamically enabling `SoftTargetNameplateInteract` only while soft-targeting a matching harvestable node (restoring immediately when looking away so NPCs, corpses, and quest icons stay unaffected).
- **Known-spot proximity alerts & persistent Gather Vision**: Added a configurable proximity alert (default `60 yd`, adjustable via `/hv vision alert [on|off|<yards>]`, `/hv proximity alert`, or `Esc → Options → AddOns → Harvester`) that clusters nearby unvisited recorded spots into a single ping (silently folding newly entered cluster spots while active) and displays free-form, live-rotating directional arrows with `24×24` resource icons and distances orbiting around the center of the screen (automatically merging roughly overlapping bearings into one arrow with a count, automatically pausing during combat and resuming once out of combat), without overwriting live soft-interact callouts; also persisted Gather Vision across reloads/logins while restoring CVars cleanly on logout and enabling `SoftTargetWithLocked`, `SoftTargetInteractOnlyInRange`, and `SoftTargetInteractRangeIsHard` so soft-interact works even with a mob targeted.
- **Native Options panel (`Esc → Options → AddOns → Harvester`)**: Added a Blizzard AddOns settings panel for per-character node filters, map/minimap pin toggles, proximity radius and visited cooldown steppers, Waypoint HUD scale/lock/arrow/supertrack options, Gather Vision & node sharing toggles, and quick action buttons, accessible via `/hv settings` or the new title-bar gear button (#232).
- **Gather Vision (`/hv vision` & footer Vision button)**: Added a toggleable farming visibility mode that enables floating soft-interact icons and outlines on nearby harvestable nodes, flashes a brief auto-hiding on-screen node callout banner (dismissed automatically after 2s or when you begin gathering) with an optional chime via `PLAYER_SOFT_INTERACT_CHANGED` (respecting active profession filters and 12.0 secret values), and supports optional ground clutter reduction (`/hv vision clutter`), cleanly restoring all player settings when disabled or on logout (#225).
- **Ping Spot button**: Added a Ping button on each Harvester Node Browser row that drops Blizzard's native 3D SuperTracked pin on the spot and pulses an animated ping ring on your Minimap when nearby (≤ 150 yd) or opens and pulses the spot on the World Map when far away.
- **Minimized live mini-radar bar**: Collapsing Harvester now shrinks the title bar to a compact `330px` HUD strip displaying the nearest Ready spot (or active route target) with its category icon, live yard distance, and smoothly rotating direction arrow.
- **Minimize/collapse button**: Added a `-` / `+` minimize button in the Harvester Node Browser title bar (and double-click title bar support) to collapse the window down to its title bar while keeping it pinned in place, matching Squawker.
- **Lockpicking chests & footlockers**: Added **Pick Lock** (`1804`) and `Requires Lockpicking` skill-error recording for world locked chests, Rogue lockpicking footlockers (`Battered`, `Waterlogged`, `Dented`, `Mossy`, `Scarlet Footlocker`), and `Practice Lockbox` while ignoring bag lockboxes and locked doors; enabled `treasure` pins in `auto` filter mode so recorded chests appear on the World Map and Minimap by default.
- Initial Harvester addon for WoW: Forever:
  - Automatic gathering node recording for Mining veins, Herbalism nodes, Fishing pools, and world chests (including custom WoW: Forever node names) with coordinate deduplication.
  - Profession-aware auto-filtering (shows only node categories matching your active professions by default) with manual filter overrides (`/hv filter`).
  - Zoom-aware World Map pins (hidden on World/zoomed-out Continent views, projected onto Continent maps when mouse-wheel zoomed in, and shown across Zone maps with recently visited nodes dimmed and counter-scaled on zoom) plus proximity-filtered Minimap pins (300 yd radius, hidden for 10 minutes once visited within 25 yd).
  - World Map route lines and click-to-waypoint pins.
  - Nearest-Neighbor + 2-opt farming loop optimizer (`/hv route`) with automatic arrival advancement.
  - Draggable on-screen directional waypoint HUD displaying the node's icon, live distance, route progress, and an orbital rotating pointer arrow, plus optional sync to Blizzard's native 3D SuperTracked pin.
  - Centered transparent FarmHUD minimap overlay (`/hv hud`) with N/E/S/W compass ring and `/hv track` helper for enabling missing gathering trackings.
  - Harvester Node Browser window (`/hv` / `/hv ui`) styled to match Squawker's warm parchment-and-gold theme, listing recorded and visited nodes with zone names, coordinates, gather counts, cooldown status, click-to-waypoint, single-node delete, and quick Route / FarmHUD / Reset Visited controls.
  - Live and on-demand player-to-player node sharing over addon messaging (`HRVST` prefix) across Guild, Party/Raid, and Whisper (`/hv share`, plus a **Share** button in the Harvester window), alongside `/hv export` / `/hv import` strings.
