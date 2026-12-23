# Changelog

All notable changes to **Azerotchi** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- **Social Comm Protocol & Peer Presence Foundation (#432):** Added `World/Comm.lua` with versioned `CHAT_MSG_ADDON` (`AZEROTCHI1`) transport over `PARTY`, `RAID`, `GUILD`, and `WHISPER`, per-channel/per-peer rate limiting, combat/lockdown suppression, `issecretvalue` guards, strict `Store.ValidatePetName` + catalog whitelist validation, a TTL-pruned live peer presence cache, and a **Social & Playdates** privacy setting (`Party & Guild`, `Party Only`, `Off`) in Options.
- **100-Milestone Expansion (#429):** Expanded the Milestones catalog from 53 to **100 milestones**, adding 1–60 leveling & tiered progression ladders (questing, dungeons, fishing, crafting, gathering, snacks/boops/naps), 9 iconic Classic dungeon & raid bosses, cozy world milestones, and **11 new hidden 1–60 surprises** to discover along the way.
- **Jump-Mimicking Companions (#427):** Companions now rarely hop along with you (12% chance with a 30s cooldown, playing `jump_mimic` + species `voice_hop.mp3`) in both the shell and roaming perches when you jump 3+ times in a row while grounded out of combat (ignoring mid-air Spacebar mashing, swimming, flying, and combat, and granting 0 XP).

### Changed
- **Locked Hidden Milestones & Sorting in Milestones UI:** Locked hidden milestones now appear in the Milestones browser as padlock placeholder cards (`Hidden Milestone`) with their rarity rendered and a spoiler-free *"This milestone is hidden. Keep playing to unlock."* message (masking name, description, category, rewards, and progress until discovered), and the list now sorts achieved milestones to the top (Poor → Legendary, then achievement date), visible locked milestones in the middle (Poor → Legendary), and unachieved hidden milestones at the absolute bottom (Poor → Legendary).
- **3D Sculpted Dialog Chrome, Shell & Scenery Polish & Tighter Shell Hitbox (#425):** Upgraded `ThemeUI` with soft outer drop shadows, directional 3D bronze frame bevels, sculpted corner clasps with domed rivets, vertical oiled-leather & crimson-wax GPU gradients, recessed card depth, and beveled scrollbars across all Azerotchi dialogs; refined `HubUI` side bookmark tabs with active-tab frame bridging; polished **Shell & Scenery** (`LINEAR` 3D shell previews with live backdrop/companion inside the preview LCD, compact progress bars on locked finishes without repeated skin names, inline `Auto (Map)` header toggle, and inset locked scenery tiles); tightened the live shell's mouse hitbox (`SetHitRectInsets`) and reshaped the inlaid **Status Jewel** to sit flush inside the 3D top bezel slot.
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
