---
name: elevenlabs-sfx
description: >-
  Generate organic, WoW-toned custom sound effects (.mp3) for World of Warcraft:
  Forever addons using the ElevenLabs Sound Effects API, audition them via a
  self-contained local HTML soundboard, and wire them safely into PlaySoundFile.
  Use whenever a user asks for custom addon SFX, creature voices, UI audio, or
  wants to replace synth/placeholder audio with realistic fantasy sound effects.
---

# ElevenLabs Custom SFX Workflow for WoW: Forever Addons

Use ElevenLabs' Sound Effects REST API (`POST https://api.elevenlabs.io/v1/sound-generation`) to generate compact, WoW-native `.mp3` clips instead of harsh procedural synth audio or copyright-encumbered client extracts.

## Security & API Key Handling

- **Never commit API keys** or write them into tracked files. `.env` and `.env.*` are gitignored at the repository root.
- Ask the user to create a temporary API key in ElevenLabs (**Developers → API Keys → Create API Key**) scoped **only** to **Sound Effects** (ideally with a 24-hour expiry) and store it in `.env` as:
  ```env
  ELEVENLABS_API_KEY=sk_...
  ```
- Remind the user they can revoke/delete the key once static `.mp3` clips are finalized (addons ship static `.mp3` files and never call ElevenLabs at runtime).

## Generating `.mp3` Clips (Zero-Dependency Node.js)

Use Node's built-in `fetch` (Node 18+) targeting `mp3_44100_128`, which is available on all ElevenLabs tiers, produces compact files (~8–35 KB per clip), and plays natively in both WoW's `PlaySoundFile` and browser `<audio>`.

- **Endpoint:** `https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128`
- **Headers:** `xi-api-key: <key>`, `Content-Type: application/json`, `Accept: audio/mpeg`
- **Body:**
  ```json
  {
    "text": "<prompt>",
    "duration_seconds": 1.0,
    "prompt_influence": 0.45
  }
  ```
- **API constraints & tuning:**
  - `duration_seconds` must be `>= 0.5` (and `<= 22.0`). Use `0.5` for crisp UI clicks, `0.6–1.3` for pet voices/foley/chimes, and `1.8–2.5` for victory fanfares.
  - `prompt_influence` around `0.60–0.65` keeps closely related clips (e.g., `sick` vs `drink` for the same species) clearly distinct.
  - **Lead with the concrete physical sound action**, name the actual **World of Warcraft** species/context directly (e.g., `"Rapid rhythmic tongue lapping water from a bowl..., World of Warcraft baby Wyvern drinking water, close-mic foley"`), and avoid repeating the same prefix across every clip of a species (prefix bias causes clips to converge).
  - **Keep beast & elemental prompts strictly non-human:** Never use human-vocal trigger words (`sneeze`, `cough`, `giggle`, `chuckle`, `sigh`, `slurp`, `groan`, `wheezy`, `pathetic`) when prompting for animals, beasts, dragons, or elementals—ElevenLabs maps those heavily to human voices (especially on `sick` and `sad` cues). Instead, describe concrete animal/elemental foley (e.g., `"low shaky animal whimper and nasal dog snort"`, `"weak raspy lizard croak"`, `"damp sputtering fire embers hissing weakly"`) and include explicit guards (`"pure animal vocalization, no human voice"` for beasts/critters; `"pure elemental sound effect, no voice, no speech, no music"` for elementals/constructs).
  - **Every new companion species gets its own bespoke voice pack:** Generate dedicated `voice_*.mp3` clips for all moods (`happy`, `sad`, `grumpy`, `annoyed`, `sick`, `eat`, `drink`, `hop`) and audition them via a local HTML soundboard rather than reusing another species' voice files.
  - Always include `"isolated"` or `"close-mic foley"` / `"clean RPG sound effect"` so clips stay dry without background music or room beds.
  - **Loudness leveling for WoW (`-12 dB`):** ElevenLabs outputs clips normalized right at `0 dBFS` (`global_gain = 210`), which plays noticeably louder than native WoW UI/pet audio (and `PlaySoundFile` has no per-call volume argument). Losslessly attenuate every generated `.mp3` by `-12 dB` (`-8` steps via `addons/Azerotchi/art/mp3_gain.mjs` / `gainDb: -12` in `sound_prompts.json`) with zero re-encoding.
- **Reference implementation:** See `addons/Azerotchi/art/generate_elevenlabs_sounds.mjs` and `addons/Azerotchi/art/mp3_gain.mjs` for a complete CLI script with `--list`, `--only <id1,id2>`, `--skip-existing`, and automatic `-12 dB` lossless leveling.

## Iterative Auditioning Workflow (Save Credits!)

1. **Start with a small 3–4 clip test batch** (`--only button,celebrate,...`) to validate tone before generating a full pack.
2. **Build a self-contained HTML soundboard** in the conversation's artifact directory (embedding `.mp3` files as `data:audio/mpeg;base64,...` URIs) because GitHub PR diffs cannot play audio files directly.
3. **Selectively re-roll** individual clips the user wants adjusted by tweaking their prompt in the generator script and running `--only <clip_id>`, then regenerating the HTML soundboard.
4. Once approved, run `--skip-existing` to complete any remaining clips, remove temporary/synth placeholder audio, and keep the generator script in `addons/<AddonName>/art/` so prompts remain reproducible.

## WoW: Forever `PlaySoundFile` Integration Rules

- **Paths:** Reference files relative to `Interface\\AddOns\\<AddonName>\\Sounds\\<clip>.mp3`.
- **Safe playback check:** Always verify `type(PlaySoundFile) == "function"`, wrap in `pcall`, and check the returned `willPlay` boolean (`local ok, willPlay = pcall(PlaySoundFile, path, channel)`) — do **not** treat `ok == true` alone as playback success or advance throttles when `willPlay` is false.
- **Throttling clock:** Use `GetTime()` (high-resolution monotonic clock, falling back to `Store.Now()` in headless unit tests) rather than whole-second `GetServerTime()`.
- **Combat & milestones:** Support a `quietInCombat` toggle (default on) that suppresses minor automatic cues during combat while still allowing major milestones (e.g., `boss_kill`, `dungeon_clear`, `level_up`, `hatch`, `evolve`).
- **Milestone coalescing:** Coalesce identical milestone file paths within a short window (~1.5s) so simultaneous events (e.g., level-up + hatch, or dungeon clear + evolve) never stack overlapping fanfares.
- **Audio channel:** Allow routing through `"SFX"` (default), `"Master"`, or `"Dialog"` in native Blizzard AddOn Settings (`Esc → Options → AddOns`).
