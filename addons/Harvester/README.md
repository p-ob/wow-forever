# Harvester

A profession-aware gathering helper for **World of Warcraft: Forever** that remembers every ore vein, herb, and fishing pool you gather, maps them for you, builds farming loops, and guides you with an on-screen directional waypoint.

## What It Does

- **Node Browser Window (`/hv`):** Open the Harvester window anytime to browse all recorded and recently visited nodes with their zone name, coordinates, gather count, and ready/visited status. Filter by **All Zones** / **This Zone**, **Visited**, or resource category, click any row to set your waypoint directly to it, delete individual nodes, or start/stop your route and FarmHUD right from the window.
- **Automatic Node Recording:** Whenever you mine a vein, pick an herb, or cast into a fishing pool, Harvester records its location and resource type automatically (merging repeat gathers of the same spot). If you click a node whose required skill is higher than yours (e.g. a Mithril Deposit at 125 Mining), Harvester still records it automatically.
- **Profession-Aware World Map & Minimap Pins:**
  - **World Map:** Shows your recorded nodes across any **Zone** map (with recently visited nodes gently dimmed) and automatically reveals projected zone pins when you mouse-wheel zoom in on a **Continent** map — while staying completely clean when zoomed out to the World/Continent overview.
  - **Minimap:** Shows nearby unvisited spots within 300 yards by default, hiding pins once you visit them (10-minute respawn cooldown) or move out of range so they never cover Blizzard's yellow tracking dots.
  - By default, only shows nodes matching your character's active professions (Mining, Herbalism, Fishing).
- **On-Screen Directional Waypoint:** Click any pin on the World Map, target the nearest node, or start a farming loop to bring up a draggable on-screen waypoint showing the resource's icon, live distance, and a rotating pointer arrow that turns with you. It also syncs with the game's built-in 3D screen waypoint pin.
- **Farming Route Loops:** Generates an optimized loop through the known nodes in your current zone, draws the route on your World Map, and automatically advances to the next node as you arrive at each spot.
- **Centered Farming Minimap (FarmHUD):** Toggle a centered minimap overlay with cardinal directions (`N / E / S / W`) that hides the map terrain so native yellow tracking dots shine brightly around your character without blocking mouse clicks in the world.
- **Gather Vision (`/hv vision`):** Toggle on-screen visibility helpers while farming — adds floating icons and glowing outlines to nearby herbs, ore veins, and chests, shows free-form live-rotating directional arrows around your character when approaching known spots (clustering nearby spots within 60 yards into one alert and merging overlapping directions), flashes a brief callout when facing a live node, and optionally reduces decorative ground clutter while active (automatically remembered between sessions and cleanly restored on logout).
- **Settings Panel (`Esc → Options → AddOns → Harvester`):** Configure your per-character node filter, map pins, proximity radius, visited cooldown, Waypoint HUD scale and lock, Gather Vision options, and live node sharing from WoW's native AddOns menu — or jump straight there with the gear icon or `/hv settings`.
- **Player-to-Player Node Sharing:** Automatically shares newly discovered nodes with guildmates and party/raid members who also run Harvester, and lets you push all nodes for a zone with the **Share** button in the Harvester window or `/hv share` (plus `/hv export` / `/hv import` for copying strings outside the game).

## Quick Start

1. Install Harvester from the repository root:
   ```powershell
   .\scripts\install.ps1 Harvester
   ```
2. Launch WoW: Forever (or `/reload` if already installed).
3. Gather ore, herbs, or fishing pools — Harvester records them automatically. Type `/hv` anytime to open the node browser window.

## Slash Commands

Use `/hv` or `/harvester`:

- `/hv` or `/hv ui` — Open or close the Harvester node browser window.
- `/hv settings` — Open Harvester in **Options → AddOns** *(also `options` or `config`)*.
- `/hv status` — Show your detected professions, filter mode, node counts, and route status in chat.
- `/hv route` — Start (or stop) an optimized farming loop in your current zone (`/hv route next`, `/hv route prev`, `/hv route stop`).
- `/hv nearest` — Point the waypoint HUD to the closest known node in your current zone.
- `/hv hud` — Toggle the centered transparent minimap overlay.
- `/hv vision [on|off|clutter|callout|sound|alert [on|off|<yards>]]` — Toggle Gather Vision node highlights, on-screen callouts, chimes, ground clutter reduction, or known-spot proximity alerts (default `60` yards).
- `/hv filter <auto|all|mining|herbalism|fishing|treasure>` — Switch which resource types are shown.
- `/hv pins` — Show or hide World Map and Minimap pins.
- `/hv proximity [on|off|<yards>]` — Toggle proximity pin filtering or change the display radius (default `300` yards).
- `/hv track` — Turn on any missing gathering tracking filters (`Find Minerals`, `Find Herbs`, `Find Fish`).
- `/hv supertrack` — Toggle syncing the active waypoint with the game's native 3D waypoint pin.
- `/hv lock` / `/hv unlock` — Lock or unlock dragging the on-screen waypoint HUD.
- `/hv share [guild|party|raid|<player>|on|off]` — Share recorded nodes for your current zone with guildmates, your group, or a specific player (or toggle live sharing on/off).
- `/hv export` / `/hv import <string>` — Copy/paste recorded nodes for your current zone.
- `/hv clear [visited]` — Clear recorded nodes in your current zone, or reset visited cooldowns.
- `/hv help` — Show all commands in chat.

---

For development setup, testing, and WoW: Forever notes, see the repository [README](../../README.md) and [AGENTS.md](../../AGENTS.md).
