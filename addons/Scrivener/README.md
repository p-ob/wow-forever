# Scrivener

A lifetime, character, and session stats ledger for **World of Warcraft: Forever** that tracks everything from kills, deaths, and gold flow to jumps, hearthstones, and favorite zones.

## What It Tracks

- **Movement & Habits:** Total jumps (plus jumps in cities/inns and jumps in combat), distance traveled (total, on foot, mounted, and swimming), time mounted, swimming, on flight paths, resting, AFK, and dead/ghost, hearthstones used, emotes performed (and top emotes), screenshots taken, bags and World Map opened, logins, and `/reload` count.
- **Combat & Survival:** Killing blows, elites & rares slain, boss encounters defeated, critters slain, lifetime PvP Honorable Kills, longest kill streak, fights entered, time in combat, longest fight, spells cast (and most-cast spells), deaths, resurrections, close calls (surviving a fight after dipping below 10% health), longest deathless streak, and consumables (food, drinks, potions/elixirs, bandages).
- **Economy & Loot:** Gold earned and spent, peak gold held, repair bills paid, largest single repair, items looted by rarity (poor through legendary), items sold to vendors, auctions posted, gear pieces equipped, plus vendor, Auction House, mailbox, and trade visits.
- **World & Quests:** Total XP earned, XP from quests, top zones by XP, quests accepted, completed, and abandoned, levels gained, leveling splits, dungeons & raids entered and time spent (plus a per-dungeon breakdown), areas discovered, zone transitions, top zones by time spent, flight paths taken, and professions & gathering (herbs, ore, skinning, fishing casts & catches, items crafted, disenchanted, and locks picked).
- **World Map Trails & Desire Paths:** Automatically records your open-world travel routes—including ground travel, flight paths, and boat & zeppelin voyages—and overlays them on the World Map. See crisp color-coded trails for your current session (foot, mounted, swimming, ghost, flight path, and transport) with older-to-newer fade and directional chevrons, glowing lifetime "desire paths" colored by traffic heat or character class across your alts, silver flight-path overlays on zone and continent maps, and dashed sea & airship lanes across the Azeroth world map. Use the compact **Trails** controls on the World Map to toggle the overlay, switch between Session, Character, and Account views, switch color and transit layers, or filter desire paths by time window (**All**, **30d**, **7d**, **Today**).

## Viewing Your Ledger

- **Automatic first-run sync:** On a fresh install, Scrivener automatically seeds your character's lifetime totals with data WoW already tracks (completed quests, total `/played` time, PvP Honorable Kills, and any available Blizzard Statistics) without affecting your current session counters.
- Click the **Scrivener** minimap button (or type `/scriv`) to open the ledger window.
- Switch between **Session**, **Character**, and **Account** (all characters combined) at the top of the window.
- Browse the **Highlights** overview for headline totals and fun facts, unlock tiered wax-seal achievements in **Deeds** (with progress bars and toggleable unlock banners), read your auto-recorded adventure timeline in **Chronicle** (or click **+ Pen Note** / run `/scriv note <text>` to add your own memories), compare all your alts side-by-side in **Roster**, explore individual category tabs, or use the search box to filter any stat.
- Right-click the minimap button for a quick menu (open/hide, print summary to chat, reset session, or hide the minimap button).

## Slash Commands

- `/scriv` or `/scrivener` — Toggle the Scrivener ledger window.
- `/scriv options` — Open Scrivener in WoW's **Options → AddOns** settings menu (customize map route colors, trail defaults, and WoW stat syncing).
- `/scriv summary` — Print a quick character summary to chat *(add `session` or `account` for other scopes)*.
- `/scriv note <text>` — Pen a custom entry into your character's Chronicle.
- `/scriv reset` — Reset current session stats.
- `/scriv seed` — Re-sync lifetime stats from WoW.
- `/scriv toasts` — Toggle Deed unlock toast banners.
- `/scriv trails [session|character|account|both|paths|heat|class|all|30d|7d|today|falloff <days|off>|transit|clear]` — Toggle or configure the World Map route overlay.
- `/scriv minimap` — Show or hide the minimap button.
- `/scriv help` — List available commands.

## Installation

1. Download the latest release from the [Releases page](https://github.com/p-ob/wow-forever/releases).
2. Extract the `Scrivener` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Start the game and enable **Scrivener** at the character select screen if needed.

## Contributing

Developer setup, source layout, and testing notes are in the [repository README](../../README.md) and [`AGENTS.md`](../../AGENTS.md).
