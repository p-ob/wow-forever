# Changelog

All notable changes to **Yapper** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this addon adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.5.0] - 2026-12-01

### Added
- **Party `Stats` sub-tab (`Chat | Roster | Loot | Stats`)**:
  - Live `C_DamageMeter`-backed combat stats supporting **Damage**, **Healing**, **Absorbs**, **Damage Taken**, **Avoidable**, **Interrupts**, **Dispels**, and **Deaths** (left-click metric button to cycle, right-click to pick directly).
  - Session selector for **Overall**, **Current**, and individual recorded pulls/boss fights.
  - Class-colored `StatusBar` rows with rank, spec/class icon, total + rate + share %, hover tooltips, click-to-expand spell breakdowns, **Share** (top 5 to party/raid chat or right-click to copy), and two-click **Reset** (right-click to toggle WoW's `damageMeterResetOnNewInstance` CVar).
  - 12.0 secret-value safe rendering in combat via native `StatusBar` and `FontString` widgets.
  - **Party-scoped resets & archived run snapshots**: automatically resets `C_DamageMeter` when joining a new party (preserved across `/reload`), snapshots non-secret `Overall` stats and top spells after combat and on archive, and displays saved scoreboards on archived party threads.
- **Live member status on `Roster` cards**: Tank/Healer/DPS role badges (`[T]`/`[H]`/`[D]`), `DEAD`/`GHOST` indicators, member zone (highlighted in amber when in a different zone), and right-click role assignment (`UnitSetRole`) for yourself (or any group member if leader/assistant).
- **Confirmed `Re-invite Party` on archived runs**: two-click confirmed button on archived `Roster` tabs excluding self and current group members, with staggered invites and a cooldown.
- **Quick `Quests` share button**: live party toolbar menu to share all shareable quests, current-zone quests, or an individual quest via `C_QuestLog` + `QuestLogPushQuest` (staggered with a cooldown).
- **`Loot` winner tally strip**: compact `Won:` summary bar at the top of the `Loot` tab with a Need/Greed/Other hover tooltip.

### Changed
- **Minimized `Enter` key behavior**: pressing `Enter` while Yapper is minimized now expands the window to the `Chat` tab without auto-focusing the compose input; a second `Enter` (or `Enter` while already expanded) focuses the compose box.
- **`/` key capture**: when Enter capture is enabled, pressing `/` now opens and focuses Yapper's compose input pre-filled with `/` instead of opening Blizzard's default chat box (protected Blizzard commands still hand off cleanly on submit).
- **Party header `Members:` strip**: displays first names only so full 5-player groups fit cleanly on one line.

### Fixed
- **Duplicate `Rolling...` loot rows**: matched `START_LOOT_ROLL` and `CHAT_MSG_LOOT` entries by item ID + name (not just exact hyperlink string, which differs between `|cnIQ*:` and `|cff*` / colon fields) and pruned orphaned pending rows so each drop renders as a single row.
- **Shift-click quest linking**: post-hooked `QuestMapLogTitleButton_OnClick` so Shift-clicking a quest in the Quest Log (`L`) inserts its quest hyperlink into Yapper's focused compose box.

## [0.4.0] - 2026-11-30

### Added
- Two-pane **Chat** client (`All Chat`, channels, two-way character & Battle.net DMs, live/archived party & raid threads with `Chat | Roster | Loot` sub-tabs, Blizzard Party Voice controls, leader tools, ready checks, pull timers, and Need/Greed/Pass loot history).
- **Analytics (Yap Meter)** leaderboards, zone breakdowns, faction split bar, and standalone **Player Profiles**.
- **Settings** panel, minimap launcher button, and 12.0 / Midnight secret-value safety guards.
