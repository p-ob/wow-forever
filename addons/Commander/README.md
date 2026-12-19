# Commander

A lightweight, role-aware combat and group awareness HUD for **World of Warcraft: Forever** — built for Tanks, Healers, and DPS (including hybrid classes like Druids).

## What It Shows

- **Target Threat Meter:** Displays a sorted, class-colored threat list for your current hostile target, highlights your lead over #2 when tanking, and keeps your own row visible if you fall outside the top rows.
- **Automatic Safe Mode:** In encounters where detailed threat numbers are restricted, Commander automatically switches to a clean color-coded aggro status bar (`Tanking`, `Losing Aggro`, `High Threat`, `Safe`) showing who currently has aggro.
- **Pack Aggro Strip:** While fighting multiple enemies, shows an at-a-glance status bar for off-target mobs and calls out any loose mob and who it is targeting (hover for the full breakdown).
- **Role-Aware Buff & Stance Watchdog:**
  - *Tank mode:* Reminds you when Righteous Fury (Paladin), Defensive Stance (Warrior), or Bear / Dire Bear Form (Druid) is missing.
  - *Healer mode:* Reminds you when key buffs like Mark of the Wild (Druid), Fortitude (Priest), a Blessing (Paladin), or Water/Lightning/Earth Shield (Shaman) are missing.
- **Group Watch (Healer Watch / Tank Watch):**
  - *Tank & DPS modes:* Tracks your group healer's mana, drinking state, and alerts immediately with sound and a pulsing border if a healer pulls aggro (hover to see all watched healers).
  - *Healer mode:* Flips to **Tank Watch**, tracking your tank's health percentage, aggro status, and dead/offline state (hover to see all watched tanks).
- **Dispel Watch (Healer Mode):** Flags party or raid members afflicted by debuffs your class can cure (Curse/Poison for Druids, Magic/Disease for Priests, Magic/Poison/Disease for Paladins, Poison/Disease for Shamans), color-coded by debuff type with a hover breakdown.
- **Healer Aggro Alert:** Immediately flashes an urgent **AGGRO ON YOU!** banner and plays a danger alert if you pull aggro while healing — even while targeting friendly party members.

## Using Commander

Drag the Commander window anywhere on screen while unlocked (positions save automatically), or use the buttons in the top-right corner of the title bar to lock dragging or open **Options → AddOns → Commander**. By default, the HUD hides out of combat unless a buff/stance is missing, someone needs a dispel, or your watched healer/tank needs attention.

All settings (per-character role and pinned healer/tank, strip and alert toggles, HUD scale, max threat rows, preview mode, lock, and reset) can be configured directly under **Esc → Options → AddOns → Commander** or via `/commander settings`.

In `auto` role mode, Commander follows your group role assignment and automatically adapts to Druid forms (Bear/Dire Bear = Tank, Cat/Moonkin = DPS, Caster/Tree of Life = Healer). You can also override your role per character at any time.

### Slash Commands

Use `/commander` or `/cmd`:

- `/commander settings` — Open Commander under **Esc → Options → AddOns**.
- `/commander test` — Cycle preview modes (`detailed` → `coarse` → `off`) to position and test the HUD out of combat.
- `/commander lock` / `/commander unlock` — Lock or unlock frame dragging.
- `/commander role <auto|tank|healer|dps>` — Set your active role per character (default: `auto`).
- `/commander healer [name|clear]` — Pin your current friendly target (or a named player) for Healer Watch, or clear to return to automatic detection.
- `/commander tank [name|clear]` — Pin your current friendly target (or a named player) for Tank Watch, or clear to return to automatic detection.
- `/commander combat` — Toggle auto-hide out of combat.
- `/commander sound` — Toggle audio alerts.
- `/commander watchdog` — Toggle the buff/stance reminder.
- `/commander pack` — Toggle the off-target pack aggro strip.
- `/commander groupwatch` — Toggle the Healer Watch / Tank Watch strip.
- `/commander dispel` — Toggle the Dispel Watch strip.
- `/commander scale <0.5-2.0>` — Resize the HUD.
- `/commander rows <1-12>` — Set the maximum number of visible threat rows.
- `/commander toggle` — Manually show or hide the HUD.
- `/commander reset` — Reset settings and window position to defaults.

## Installation

Install from the repository root using the install script:

```powershell
.\scripts\install.ps1 Commander
```

Or copy `addons/Commander/src` into your `World of Warcraft\_forever_\Interface\AddOns\Commander` folder.

For development, testing, and repository details, see the root [`README.md`](../../README.md) and [`AGENTS.md`](../../AGENTS.md).
