# WoW: Forever DB2 Reference Data (`docs/db2/`)

This folder stores a committed snapshot of World of Warcraft: Forever (`wowf`) client DB2 reference data exported from [Wago.tools](https://wago.tools/db2) so addons can match buffs, debuffs, and spells by canonical numeric `spellId` instead of fragile localized string matching.

## Current Snapshot

Check [metadata.json](metadata.json) (or run `.\scripts\query-spells.ps1 -Meta`) for exact provenance:

- **Product:** `wowf` (World of Warcraft: Forever / Camelot)
- **Client Build:** `1.60.1.71542` (Interface `16001`)
- **Snapshot Date:** `2026-12-22`
- **Source:** `https://wago.tools/db2/SpellName/csv?build=1.60.1.71542`
- **Committed Table:** `SpellName.csv` (`ID,Name_lang` — 33,189 spells)

## Querying & Updating

Use `scripts/query-spells.ps1` to search spells offline or refresh the snapshot when Blizzard ships new WoW: Forever patches or content:

```powershell
# Show snapshot build, interface, date, and row count
.\scripts\query-spells.ps1 -Meta

# Search spells by name (case-insensitive substring or regex)
.\scripts\query-spells.ps1 -Search "Campfire"
.\scripts\query-spells.ps1 -Search "^(Food|Drink)$" -Regex

# Look up specific spell IDs
.\scripts\query-spells.ps1 -Id 7353, 1229739, 1229741

# Refresh docs/db2/SpellName.csv and metadata.json to the latest wowf build on Wago.tools
.\scripts\query-spells.ps1 -Update

# Pin to a specific build, or also pull SpellEffect.csv locally (gitignored) for EffectAura queries
.\scripts\query-spells.ps1 -Update -Build 1.60.1.71542 -IncludeEffects
```

## Maintenance Notes

- When WoW: Forever adds new content (camping tiers, seasonal bonfires, custom foods/drinks, racial abilities), run `.\scripts\query-spells.ps1 -Update`, review the `git diff` on `docs/db2/SpellName.csv`, and add any new `spellId` entries to the relevant addon lookup tables.
- `SpellEffect.csv` (~4 MB) is intentionally gitignored so the repo stays lightweight; pass `-IncludeEffects` to `-Update` whenever you need to inspect `EffectAura` values locally.
