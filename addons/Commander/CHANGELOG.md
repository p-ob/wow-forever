# Changelog

All notable changes to **Commander** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed
- Updated Commander's addon logo and in-game icon (`icon.tga`) to a multi-role crossed-swords, shield, and golden starburst crest matching the P-OB addon suite.
- Renamed **Tanker** to **Commander** (`/commander`, `/cmd`) with clean `CommanderDB` and per-character `CommanderCharDB` SavedVariables, expanding it into a role-aware combat HUD for Tanks, Healers, and DPS.
- Extended `/commander role <auto|tank|healer|dps>` with a dedicated `healer` role and automatic Druid shapeshift form detection in `auto` mode (Bear / Dire Bear = Tank, Cat / Moonkin = DPS, Caster / Tree of Life = Healer).
- Scoped `role`, `pinnedHealer`, and `pinnedTank` per character in `CommanderCharDB` while keeping frame layout, scale, and display toggles account-wide (#221).
- Migrated the HUD theme palette and border helper (`UI.lua`) to the embedded shared `POBUI` library (`libs/POBUI/`) (#164).

### Added
- **Native Options Panel (`Esc → Options → AddOns → Commander`):** Configure per-character role (`Auto`/`Tank`/`Healer`/`DPS`), pinned healer/tank, strip & alert toggles, HUD scale, max threat rows, preview mode, lock, and reset directly in Blizzard Options — reachable via `/commander settings` (or `/cmd settings`) and a new gear button in the HUD header.
- `/commander rows <1-12>` slash command to configure max visible threat rows.
- **Tank Watch** strip (active in Healer mode): tracks group tanks' health percentage, combat aggro state, and dead/offline status with automatic detection (assigned role, main tank, or 5-man fallback) and `/commander tank [name|clear]` pinning.
- **Dispel Watch** strip (active in Healer mode): scans party and raid members for debuffs curable by your class (Curse/Poison for Druids, Magic/Disease for Priests, Magic/Poison/Disease for Paladins, Poison/Disease for Shamans, Curse for Mages) with color-coded display and hover tooltip.
- **Healer Buff Watchdog**: reminds healers when key buffs are missing (Mark of the Wild / Gift of the Wild, Fortitude, Paladin Blessings, Shaman Shields).
- **Healer Aggro Alert**: displays an urgent `AGGRO ON YOU!` banner with pulsing red border and danger sound whenever a healer gains aggro, even without a hostile target selected.
- Secret-safe Target Threat Meter (Detailed Mode + Coarse Safe Mode), off-target Pack Aggro strip, Tank Buff & Stance Watchdog, and Healer Watch strip.
