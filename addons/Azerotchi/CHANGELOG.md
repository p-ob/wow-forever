# Changelog

All notable changes to **Azerotchi** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed
- **Sculpted 3D Heirloom Shells & Pulsing Campfire Runes (#423):** Upgraded the default **Heirloom Bronze** shell and all 4 unlockable finishes (**Stormwind Silver**, **Orgrimmar Iron**, **Dalaran Arcane**, and **Emerald Grove**) to bespoke `512×512` sculpted 3D Warcraft artwork with `LINEAR` filtering, inlaid Status Jewel socket, glowing carved flank runes (which pulse with warm firelight when resting by a campfire or incubating a Toasty Egg, and shimmer in your skin's rune color during celebrations/evolutions), glossy blank cabochon buttons, and a subtle recessed LCD inner drop shadow while keeping the companion screen crisp pixel art.
- **Status Jewel & Pet Info Wellness View:** Replaced the three unlabeled upper shell pips with a single inlaid **Status Jewel** (emerald/amber/ruby with live hover breakdown, click to open Pet Info), simplified the **Pet Info → Companion** left pane by removing the redundant *Take Off Cosmetic* button, and sub-tabbed the right pane into **Wellness & Status** (labeled Fullness/Mood/Energy bars, active buffs, Growth XP, and lifetime Adventure Summary stats) and a **scrollable Owned Gear Bag**.
- **Spell-ID Aura Detection:** Switched campfire/bonfire, food/drink, slow-fall/glide, and fall-immunity buff detection to canonical WoW: Forever (`1.60.1.71542`) numeric `spellId` tables (including *Welcoming Campfire*, *Camp Benefits*, *Walk on Air*, and Classic/Forever *Ice Block*), reducing reliance on fragile English substring matching.
- **Canonical World Event Hooks:** Replaced English chat-line parsing for emotes (`DoEmote` / `C_ChatInfo.PerformEmote` tokens), fishing catches (`LOOT_OPENED` + `IsFishingLoot()`), and crafting XP (`UNIT_SPELLCAST_SUCCEEDED` recipe completions), and added WoW: Forever (`1.60.1.71542`) gathering spell IDs, hearthstone spell IDs, and zone `uiMapID`s (*Mount Hyjal*, *Zephras Isle*, *Riverglades*, *Shen'dralas*).

## [0.1.0] - 2026-12-22

### Added
- Initial public release of **Azerotchi** for **World of Warcraft: Forever** (`16001`).
- **Pocket Companion Shell & Free-Range Roaming:** Adopt an egg, care for your companion with **Snack**, **Pet / Boop**, and **Nap**, or let them hop out of the shell to roam around your UI.
- **Starter & Unlockable Roster:** Choose from 9 starter species — one for every WoW: Forever playable race — roll a **Mystery Egg**, and discover rare unlockable companions as you adventure.
- **Living-World Reactions & Scenery:** Companions grow from Egg to Adult and react to your adventures across Azeroth, with discoverable biome backdrops, real-time day/night skies, live weather, and custom sound effects.
- **Pet Info Hub & Companion Daycare:** Browse wearable hats and shell finishes in the **Wardrobe**, track tiered and hidden **Milestones**, read your companion's **Pet Journal**, and manage resting pets across your characters in the **Companion Daycare** playpen.
