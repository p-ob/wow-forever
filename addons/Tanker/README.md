# Tanker

A lightweight, tank-focused threat and group awareness HUD for **World of Warcraft: Forever**.

## What It Shows

- **Target Threat Meter:** Displays a sorted, class-colored threat list for your current target and highlights your lead over #2 in the header so you know at a glance whether a mob is locked down.
- **Automatic Safe Mode:** In encounters where detailed threat numbers are restricted, Tanker automatically switches to a clean color-coded aggro status bar (`Tanking`, `Losing Aggro`, `High Threat`, `Safe`) along with who currently has aggro.
- **Pack Aggro Strip:** While fighting multiple mobs, shows how many nearby off-target enemies are **secure**, **slipping**, or **loose** so you can catch stray mobs before they reach your healer.
- **Tank Buff & Stance Watchdog:** Shows a clear reminder banner when your threat buff or stance is missing (Righteous Fury for Paladins, Defensive Stance for Warriors, Bear / Dire Bear Form for Druids).
- **Healer Watch:** Tracks your group healer's mana percentage, drinking state, and alerts immediately if a healer pulls aggro.

## Using Tanker

Drag the Tanker window anywhere on screen while unlocked (positions save automatically). By default, it hides out of combat unless a tank buff is missing or your group's healer is low on mana, drinking, or dead.

### Slash Commands

Use `/tanker` or `/tk`:

- `/tanker test` — Cycle preview modes (`detailed` → `coarse` → `off`) to position and test the HUD out of combat.
- `/tanker lock` / `/tanker unlock` — Lock or unlock frame dragging.
- `/tanker role <auto|tank|dps>` — Switch between Tank and DPS alert/watchdog behavior (default: `auto`).
- `/tanker healer [name|clear]` — Pin your current friendly target (or a named player) for Healer Watch, or clear to return to automatic detection.
- `/tanker combat` — Toggle auto-hide out of combat.
- `/tanker sound` — Toggle audio alerts on aggro changes.
- `/tanker watchdog` — Toggle the tank buff/stance reminder.
- `/tanker pack` — Toggle the off-target pack aggro strip.
- `/tanker healerwatch` — Toggle the Healer Watch strip.
- `/tanker scale <0.5-2.0>` — Resize the HUD.
- `/tanker toggle` — Manually show or hide the HUD.
- `/tanker reset` — Reset settings and window position to defaults.

## Installation

Install from the repository root using the install script:

```powershell
.\scripts\install.ps1 Tanker
```

Or copy `addons/Tanker/src` into your `World of Warcraft\_forever_\Interface\AddOns\Tanker` folder.

For development, testing, and repository details, see the root [`README.md`](../../README.md) and [`AGENTS.md`](../../AGENTS.md).
