# Changelog

All notable changes to **Tanker** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed
- Scoped `role` and `pinnedHealer` per character in `TankerCharDB` (with one-time migration from legacy `TankerDB` fields) so overriding role or pinning a healer on one character does not bleed onto alts, while keeping frame layout, scale, and display toggles account-wide (#221).
- Migrated Tanker's HUD theme palette and border helper (`UI.lua`) to the embedded shared `POBUI` library (`libs/POBUI/`) (#164).
- Overhauled the Tanker HUD to match WoW: Forever and the P-OB addon aesthetic: carved stone (`UI-Background-Rock`) backdrop, marble header bar (`UI-Background-Marble`), antique bronze/gold borders, native WoW role and class icons on threat and healer bars, and a header lock toggle button.
- Improved HUD combat readability and stability: anchored frame growth from the top edge to prevent vertical jumping, bounded bar/header text to prevent overlap, pinned the player's own threat row when ranked below `maxRows`, class-colored the Safe Mode aggro holder directly on the bar, upgraded the Pack Aggro strip with a segmented status bar and loose-mob target callout, added hover tooltips for Pack Aggro and multi-healer lists, and added pulsing urgency glows plus audio alerts for healer aggro and loose pack mobs.

### Added
- Secret-safe Target Threat Meter with automatic switching between Detailed Mode (sorted party/raid threat bars + lead over #2) and Coarse Mode (0–3 aggro state + target's target).
- Off-target Pack Aggro strip scanning visible combat enemies for secure, slipping, and loose mobs.
- Tank Buff & Stance Watchdog for Paladin (Righteous Fury), Warrior (Defensive Stance), and Druid (Bear / Dire Bear Form).
- Healer Watch strip tracking healer mana, drinking status, and healer aggro alerts, with automatic detection and `/tanker healer` pinning.
- Slash commands (`/tanker`, `/tk`) including preview test modes, role switching, locking, scaling, and toggles.
