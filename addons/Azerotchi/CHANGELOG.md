# Changelog

All notable changes to **Azerotchi** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- Cozy retro-pixel SFX & per-species voice variations (`Sound.lua`, `Sounds/*.wav`): 8 shared care/milestone cues plus 5 species × 3 mood voice clips (`happy`, `sad`, `grumpy`) and `voice_egg`, with native audio settings (enable toggle, Quiet in Combat, channel selector, and Test Voice button) (#258).
- Uncontained Mode (`RoamUI.lua`): free-range screen-edge roaming sprite with expressive speech/emote bubbles, anti-yo-yo calm cooldown timer after combat, manual "Let Out / Call Home" shell button & `/tchi roam|contain` commands, `Contained Mode Only` & `Auto-Contain in Combat` enforcement, and dungeon-clear victory pop-out celebration (#251).
- WoW gameplay mirroring & dungeon hooks (`Hooks.lua`): secret-safe `UNIT_AURA` eat/drink mirroring, death/resurrect reactions, resting & zone-aware backdrops, quest/level-up/XP growth, emote mirroring (`/thanks`, `/dance`, `/wave`, `/pet`), fishing/movement hooks, strict dungeon containment (`IsInInstance()`), `ENCOUNTER_END` boss cheers, and `LFG_COMPLETION_REWARD` / final-boss dungeon clear celebrations (#248).
- Contained Mode round/egg Azerotchi shell UI with recessed screen, need pips, curved care buttons, minimized badge pill, Egg Adoption Picker (Choose vs. Mystery with racial affinity highlight), dedicated Menagerie pet management panel, and native Blizzard Options panel (`Esc → Options → AddOns → Azerotchi`) (#250).
- 2D color pixel-art assets (alpha-masked round/egg Azerotchi shell, 4 zone backdrops, 16 expressive reaction overlays, 6 animated eggs, and 8-state Baby/Adult sprite sheets for all 5 starter species) plus `Assets.lua` & `Animator.lua` sprite-sheet and micro-motion animation engine (#247).
- Initial Azerotchi scaffold, data-driven starter species roster (Gryphon, Wyvern, Moonkin Hatchling, Whelpling, Murloc), and Mystery Egg playstyle weighting.
- Core pet simulation with Fullness, Energy, and Mood needs, offline decay cap, grumpy-not-dead state, and Egg → Baby → Adult progression.
- Account-wide Menagerie with per-character active pet support, optional shared-pet mode, and zero-decay pausing for inactive companions.
- Slash commands (`/azerotchi` / `/tchi`) for adopting, caring for, inspecting, and switching companions.
