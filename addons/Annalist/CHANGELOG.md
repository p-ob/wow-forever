# Changelog

All notable changes to **Annalist** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.0.0] - 2026-12-31

### Added
- **Lifetime, Character & Session Stats Ledger:** Tracks Session, Character, and Account-Wide career stats across **Movement & Habits**, **Combat & Survival**, **Economy & Loot**, and **World & Quests** (including XP earned, quest XP, XP/hr, and per-dungeon runs & time), with session continuity across `/reload`.
- **Automatic First-Run Seeding:** Seeds lifetime character totals from WoW's existing history (completed quests, `/played` time, PvP Honorable Kills, and Blizzard Statistics) without affecting session counters, plus `/annal seed` to re-sync anytime.
- **World Map Trails & Desire Paths:** Automatic open-world route recording with World Map overlays combining travel-mode colored session trails (with directional chevrons), lifetime desire paths (by traffic heat or character class across alts), flight/transport transit layers, cross-continent boat & zeppelin voyage arcs, overlapping neighbor-zone projection, and configurable time windows (`All / 30d / 7d / Today`) and auto-falloff (`/annal trails`).
- **Deeds & Milestones:** 52 tiered achievements across 13 career lines (Bronze, Silver, Gold, and Mythic wax seals) with progress bars, hover unlock dates, automatic Chronicle entries, and toggleable unlock toast banners (`/annal toasts`).
- **The Chronicle:** Auto-recorded adventure timeline capturing level-ups, boss kills, Rare/Epic/Legendary loot, dungeon entries, close calls, and deaths, plus a **+ Pen Note** dialog and `/annal note <text>` for custom entries.
- **Alts Roster / Leaderboard:** Side-by-side comparison of all tracked characters with class-colored names, metric ranking, search filtering, and career snapshot tooltips.
- **Minimap Button & Native Options Panel:** Draggable minimap button with hover summary and quick menu, `/annal` / `/annalist` slash commands, and a native **Options → AddOns → Annalist** settings panel (`/annal options`) with customizable map route colors.
