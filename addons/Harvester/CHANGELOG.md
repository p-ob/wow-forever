# Changelog

All notable changes to **Harvester** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- Initial Harvester addon for WoW: Forever:
  - Automatic gathering node recording for Mining veins, Herbalism nodes, Fishing pools, and world chests (including custom WoW: Forever node names) with coordinate deduplication.
  - Profession-aware auto-filtering (shows only node categories matching your active professions by default) with manual filter overrides (`/hv filter`).
  - Proximity-based World Map & Minimap pins (shown within 300 yards by default, automatically hidden once visited within 25 yards for a 10-minute respawn cooldown or when moving out of range; configurable via `/hv proximity` and `/hv clear visited`).
  - World Map route lines and click-to-waypoint pins.
  - Nearest-Neighbor + 2-opt farming loop optimizer (`/hv route`) with automatic arrival advancement.
  - Draggable on-screen directional waypoint HUD displaying the node's icon, live distance, route progress, and an orbital rotating pointer arrow, plus optional sync to Blizzard's native 3D SuperTracked pin.
  - Centered transparent FarmHUD minimap overlay (`/hv hud`) with N/E/S/W compass ring and `/hv track` helper for enabling missing gathering trackings.
  - Harvester Node Browser window (`/hv` / `/hv ui`) styled to match Squawker's warm parchment-and-gold theme, listing recorded and visited nodes with zone names, coordinates, gather counts, cooldown status, click-to-waypoint, single-node delete, and quick Route / FarmHUD / Reset Visited controls.
  - Live and on-demand player-to-player node sharing over addon messaging (`HRVST` prefix) across Guild, Party/Raid, and Whisper (`/hv share`, plus a **Share** button in the Harvester window), alongside `/hv export` / `/hv import` strings.
