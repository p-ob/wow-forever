# Azerotchi

A cozy, 2D pocket companion for **World of Warcraft: Forever** that grows from an Egg to a Baby to an Adult alongside your adventures.

## What You Can Do

- **Adopt an Egg:** Choose a classic Azerothian species egg (**Gryphon**, **Wyvern**, **Moonkin Hatchling**, **Whelpling**, or **Murloc**) or pick a **Mystery Egg** that hatches based on how you play.
- **Light, Stress-Free Care:** Keep your companion happy with quick snacks, pets, and naps. Pets never die—if neglected for a while they just get grumpy until you spend a little time with them.
- **Account-Wide Menagerie:** Raise a tailored companion for each character or toggle shared mode to bring one buddy across all your alts. Companions resting in your Menagerie pause safely without losing mood or fullness.

## Slash Commands

Use `/azerotchi` or `/tchi`:

- `/tchi` or `/tchi status` — Show your active companion's stage, species, and mood.
- `/tchi show` / `/tchi hide` / `/tchi mini` — Show, hide, or minimize the companion shell to a compact badge.
- `/tchi roam` / `/tchi contain` — Let your hatched companion roam freely along the bottom of your screen or call them back into the shell.
- `/tchi menagerie` — Open your account-wide companion Menagerie.
- `/tchi settings` — Open Azerotchi settings under **Esc → Options → AddOns**.
- `/tchi adopt [gryphon|wyvern|moonkin|whelpling|murloc|mystery] [name]` — Open the Egg Adoption Picker or adopt directly.
- `/tchi feed` — Toss your companion a snack.
- `/tchi pet` — Pet your companion to cheer them up.
- `/tchi nap` — Tuck your companion in for a quick nap.
- `/tchi list` — List all companions in your account-wide Menagerie.
- `/tchi switch <id>` — Switch your active companion.
- `/tchi shared` — Toggle between one shared account pet and per-character pets.
- `/tchi help` — Show available commands.

## Installation

Install from the repository root using the install script:

```powershell
.\scripts\install.ps1 Azerotchi
```

Or copy `addons/Azerotchi/src` into your `World of Warcraft\_forever_\Interface\AddOns\Azerotchi` folder.

For development, testing, and repository details, see the root [`README.md`](../../README.md) and [`AGENTS.md`](../../AGENTS.md).
