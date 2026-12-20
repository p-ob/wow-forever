# Changelog

All notable changes to **Azerotchi** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- **Lock Shell Position & Combat Shell Behavior** (`ShellUI.lua`, `SettingsUI.lua`, `Hooks.lua`): lock/unlock shell & badge dragging from the Right-click Quick Menu or AddOn Settings, plus a configurable **Shell in Combat** mode (**Stay**, **Fade** to 35% click-through, **Minimize** to badge, or **Hide** during pulls, automatically restoring after combat while respecting manual hide).
- Travel & cozy world dioramas (`Hooks.lua`, `Assets.lua`, `Animator.lua`, `ShellUI.lua`, `RoamUI.lua`, `Sound.lua`): expanded `backdrops.tga` with 4 new travel backdrops (`camp`, `sky`, `ocean`, `underwater`), added scene/worn prop positioning (`overlayMode`), and implemented **Cozy Fire** campfire rest (starry twilight camp with centered flickering fire, pet resting to the side with warm amber glow, gentle Energy recharge, and crackling campfire SFX), **Flight Path** soaring through clouds wearing aviator goggles & scarf + happy landing hop (`UnitOnTaxi`), **Boat** ocean deck wearing an orange life preserver, unified **Underwater / Swimming** kelp & sunbeams wearing a snorkel mask, **Stealth** tiptoe, **Hearthstone** swirl, and **Mailbox / Auction House / Vendor** reactions (#261).
- Mouse-first navigation: draggable **Minimap button** (`MinimapButton.lua`, Left-click to show/hide, Right-click for Quick Menu, with a grumpy indicator dot and "Show Minimap Button" option in Settings), **Right-click Quick Menu** on the shell, minimized badge, and Minimap button, pixel-art icons on the 3 golden care buttons, and upgraded brass-framed icon rim buttons (Menagerie, Menu & Settings, Minimize, Let Out / Call Home).
- Custom WoW-toned SFX & per-species vocalizations (`Sound.lua`, `Sounds/*.mp3`): 5 shared UI/tavern cues (`button`, `nap`, `celebrate`, `fanfare`, `voice_egg`) plus 5 species × 7 per-species voices & action foley (`happy`, `sad`, `grumpy`, `sick`, `eat`, `drink`, `hop`), with reproducible prompt manifest (`art/sound_prompts.json`) and native audio settings (enable toggle, Quiet in Combat, channel selector, and Test Voice button) (#258).
- Uncontained Mode (`RoamUI.lua`): free-range screen-edge roaming sprite with expressive speech/emote bubbles, anti-yo-yo calm cooldown timer after combat, manual "Let Out / Call Home" shell button & `/tchi roam|contain` commands, `Contained Mode Only` & `Auto-Contain in Combat` enforcement, and dungeon-clear victory pop-out celebration (#251).
- WoW gameplay mirroring & dungeon hooks (`Hooks.lua`): secret-safe `UNIT_AURA` eat/drink mirroring, death/resurrect reactions, resting & zone-aware backdrops, quest/level-up/XP growth, emote mirroring (`/thanks`, `/dance`, `/wave`, `/pet`), fishing/movement hooks, strict dungeon containment (`IsInInstance()`), `ENCOUNTER_END` boss cheers, and `LFG_COMPLETION_REWARD` / final-boss dungeon clear celebrations (#248).
- Contained Mode round/egg Azerotchi shell UI with recessed screen, need pips, curved care buttons, minimized badge pill, Egg Adoption Picker (Choose vs. Mystery with racial affinity highlight), dedicated Menagerie pet management panel, and native Blizzard Options panel (`Esc → Options → AddOns → Azerotchi`) (#250).
- 2D color pixel-art assets (alpha-masked round/egg Azerotchi shell, 4 zone backdrops, 16 expressive reaction overlays, 6 animated eggs, and 8-state Baby/Adult sprite sheets for all 5 starter species) plus `Assets.lua` & `Animator.lua` sprite-sheet and micro-motion animation engine (#247).
- Initial Azerotchi scaffold, data-driven starter species roster (Gryphon, Wyvern, Moonkin Hatchling, Whelpling, Murloc), and Mystery Egg playstyle weighting.
- Core pet simulation with Fullness, Energy, and Mood needs, offline decay cap, grumpy-not-dead state, and Egg → Baby → Adult progression.
- Account-wide Menagerie with per-character active pet support, optional shared-pet mode, and zero-decay pausing for inactive companions.
- Slash commands (`/azerotchi` / `/tchi`) for adopting, caring for, inspecting, and switching companions.
