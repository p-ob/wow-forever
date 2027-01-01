# Changelog

All notable changes to **Dowser** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- Custom **Dowser** addon logo (`assets/logo.png`) and matching in-game `64×64` icon (`src/icon.tga`).

## [1.0.0] - 2026-12-31

### Added
- **Automatic Node Recording:** Records Mining veins, Herbalism nodes, Fishing pools, world chests, and lockpicking footlockers (including custom WoW: Forever spawns) with proximity deduplication and per-resource gather counts.
- **Profession-Aware Filtering:** Automatically shows only node categories matching your active professions by default, with per-character filter overrides (`/dw filter`).
- **World Map & Minimap Pins:** Zoom-aware World Map pins (including zoomed-in Continent projection) and proximity-filtered Minimap pins with visited cooldown dimming.
- **Farming Route Optimizer:** Nearest-Neighbor + 2-opt farming loop builder (`/dw route`) with World Map route lines, per-row route checkboxes, and automatic arrival advancement.
- **Directional Waypoint HUD & Mini-Radar:** Draggable on-screen waypoint arrow with live distance, route progress, optional Blizzard 3D SuperTrack pin sync, and a collapsible mini-radar title bar.
- **FarmHUD Overlay:** Centered transparent minimap overlay (`/dw hud`) with a rotating N/E/S/W compass ring, hidden ground textures for crisp tracking dots, and a `/dw track` helper for enabling missing gathering trackings.
- **Gather Vision & Proximity Alerts:** Toggleable farming visibility mode (`/dw vision`) with in-world live soft-interact node highlights, auto-hiding callout banners, optional ground clutter reduction, and configurable orbiting directional proximity alerts for nearby known spots (automatically paused in combat, flight, or while a ghost).
- **Node Browser & Native Options Panel:** Searchable zone-grouped Node Browser (`/dw`) sorted by live proximity with expandable per-resource counts, Ping Spot button, and a native **Options → AddOns → Dowser** settings panel (`/dw settings`).
- **Node Sharing & Import/Export:** Live and on-demand zone node sharing over addon messaging across Guild, Party/Raid, and Whisper (`/dw share`), plus compact `/dw export` and `/dw import` strings.
