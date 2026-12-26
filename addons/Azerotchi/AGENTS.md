# Azerotchi Development Checklists (AI Agent & Contributor Guide)

Use these checklists whenever adding new content or features to **Azerotchi** (in addition to the root [`AGENTS.md`](../../AGENTS.md) rules for Lua 5.1, 12.0 secret-value safety, and 0 LuaLS warnings).

---

## Core Design Rules

- **Non-verbal companions:** Never add speech bubbles or "talking pet" text. Companions communicate strictly through expressive pixel animations, reaction icons, and species voice clips (#353).
- **No auto-equipped holiday/cosmetic gear:** Companions only wear hats/cosmetics the player explicitly equips in the Wardrobe (out-of-combat or in-combat). Holiday hats unlock via seasonal milestones and are equipped optionally in Wardrobe (#351).
- **Shell-only diorama scenes:** Reactions with `overlayMode = "scene"` (campfire, dining bowls, crafting/gathering props) belong strictly inside the shell viewport and must never float onto `RoamUI` perches (#350).
- **Tasteful WoW tone:** Keep milestone titles and flavor grounded in Azeroth; pop-culture nods should be rare and subtle.
- **Curated gallery & PR previews:** Keep `art/gallery/` strictly curated 1:1 with the public CurseForge & README showcase (`00-curseforge-logo.png` and `01`–`07`, regenerated via `node addons/Azerotchi/art/build_gallery.mjs`). Do **not** commit one-off QA grids or per-PR debug renders into `art/gallery/` — generate those in scratch and attach them to the PR description instead. Every new SFX clip should be auditioned via a local HTML soundboard before committing.

---

## 1. Adding a New Companion Species

- **Art (Storybook Cutout Rig & Egg Pipeline, #461):**
  - [ ] Add an egg row in `art/eggs/` and `art/process_storybook_eggs.ps1` (`Textures/eggs_storybook.tga`, `4×17+` of `128×128` with `2px` gutters; update `Assets.EGG_ROWS`, `Assets.EGG_ROW_COUNT`, and `Assets.STORYBOOK_EGGS`).
  - [ ] Author Baby & Adult modular `#FF00FF` chroma-key parts under `art/rigs/<id>/` and a rig config at `art/rigs/<id>.json` covering front, side (`walk_side`, `work_side`, `sit_side`, `fly_side`), back (`idle_back`), dance (`dance`), and all 4 varied idle rows (`idle_look`, `idle_stretch`, `idle_fidget`, `idle_groom` starting and ending on neutral `idle` frame 0/3).
  - [ ] Bake `src/Species/<id>/sprite_storybook.tga` (`8×20` of `128×128`, `2px` gutters) and `src/Species/<id>/StorybookRig.lua` with `.\addons\Azerotchi\art\bake_storybook_sheet.ps1 -Config .\addons\Azerotchi\art\rigs\<id>.json -Verify`, then pass the full 3-stage Storybook QA Gate (Section 7).
  - [ ] Register `danceMotion` / `danceFps` in `Species.LIST` (#368).
- **Bespoke Voice SFX (`.agents/skills/elevenlabs-sfx/SKILL.md`):**
  - [ ] Add all **8 mood prompts** (`happy`, `sad`, `grumpy`, `annoyed`, `sick`, `eat`, `drink`, `hop`) to `art/sound_prompts.json` — do **not** fall back to another species' voice.
  - [ ] Keep beast/elemental prompts strictly non-human: avoid `sneeze`, `cough`, `giggle`, `chuckle`, `sigh`, `slurp`, `groan`, `wheezy`, `pathetic`; append `"pure animal vocalization, no human voice"` (beasts) or `"pure elemental sound effect, no voice, no speech, no music"` (elementals).
  - [ ] Generate `-12 dB` leveled `.mp3` clips under `src/Species/<id>/voice_*.mp3` via `generate_elevenlabs_sounds.mjs` and audition them in a local HTML soundboard.
- **Code & Data:**
  - [ ] Add species ID to `AzerotchiSpeciesId` in `src/Types.lua`.
  - [ ] Register in `Species.ORDER` and `Species.LIST` in `src/Core/Species.lua` (with `rarity`, `unlockMilestoneId`, `unlockHint` if unlockable).
  - [ ] Register `TEXTURES.pets.<id>` and `EGG_ROWS.<id>` in `src/Core/Assets.lua`.
  - [ ] If unlockable: add milestone with `rewardSpeciesId` in `src/Core/Milestones.lua`, verify `Species.ResolveMystery()` excludes it, verify `full_menagerie` (*Gotta Hatch 'Em All*) remains scoped to starter species, and verify `AdoptionUI` shows locked state + live-refreshes on `OnMilestoneUnlocked`.
- **Tests & Docs:**
  - [ ] Update species count/order and voice path checks in `tests/Core.tests.lua`.
  - [ ] Update `AdoptionUI` scroll clamp offset and add unlock/lock tests in `tests/World.tests.lua`.
  - [ ] Update `CHANGELOG.md`, `README.md`, and refresh `art/gallery/` via `art/build_gallery.mjs` if the public showcase roster changed.

---

## 2. Adding a New Wearable Cosmetic (Casual or Combat)

- **Art (`art/cosmetics/` & `art/process_storybook_cosmetics.ps1`):**
  - [ ] Paint front, right-side, and back views on the 0-degree eye-level mannequin template (`art/make_mannequin_template.ps1`) and register the row in `art/process_storybook_cosmetics.ps1` (`Textures/cosmetics_storybook.tga`, `4×N` of `64×64` stamped to `Paperdoll.CANONICAL_RIM`).
  - [ ] Register the row in `Assets.STORYBOOK_COSMETICS` (`src/Core/Assets.lua`) with `overlaySize`, `sideOverlaySize`, and `canonicalRim = true`.
  - [ ] Run `.\addons\Azerotchi\art\process_storybook_cosmetics.ps1` and `.\addons\Azerotchi\art\verify_storybook_qa.ps1 -StrictWarnings`.
- **Code & Data:**
  - [ ] Add cosmetic ID to `AzerotchiCosmeticId` in `src/Types.lua`.
  - [ ] Register the milestone + `cosmetic = { id, name, slot, cell, sideCell?, overlayX, overlayY, sideOverlayX?, sideOverlayY?, overlaySize }` in `src/Core/Milestones.lua`.
  - [ ] Confirm `Core/Animator.lua` never auto-equips it without player selection in Wardrobe.
- **Tests & Docs:**
  - [ ] Update milestone/cosmetic counts and icon atlas checks in `tests/World.tests.lua`.
  - [ ] Verify side-profile cell resolution and facing flip in `tests/Core.tests.lua` if using custom `sideCell` / `sideOverlayX`.
  - [ ] Update `CHANGELOG.md` and attach a rendered QA preview PNG to the PR description (without adding one-off files to `art/gallery/`).

---

## 3. Adding a New Shell Finish

- **Art (`art/shells/` & `art/process_shells.ps1`):**
  - [ ] Add a `1024×1024` bespoke sculpted 3D shell master under `art/shells/<id>.jpg` (or `.png`) on a flat uniform dark background matching the exact silhouette, top keyring/gem, Status Jewel recess, empty screen opening, and 3 blank cabochon button sockets of `art/shells/bronze.jpg`.
  - [ ] Register the new finish in `art/process_shells.ps1` and run `.\addons\Azerotchi\art\process_shells.ps1` to generate the alpha-masked `512×512` `src/Textures/shell_<id>.tga`.
- **Code & Data:**
  - [ ] Add finish ID to `AzerotchiShellFinishId` and `AzerotchiCosmeticId` in `src/Types.lua`.
  - [ ] Register in `Assets.SHELL_FINISHES` (`src/Core/Assets.lua`) with cohesive palette colors (`badgeBorder`, `badgeBg`, `pipBorder`, `pipBg`, `growthBar`, `buttonHighlight`).
  - [ ] Register its unlock milestone (`slot = "shell"`, `shellFinishId = "<id>"`) in `src/Core/Milestones.lua`.
- **Tests & Docs:**
  - [ ] Add unlock + shell texture/palette swap assertions in `tests/World.tests.lua`.
  - [ ] Update `CHANGELOG.md` and attach a rendered QA preview PNG to the PR description (without adding one-off files to `art/gallery/`).

---

## 4. Adding a New Zone Backdrop / Biome

- **Art (`art/backdrops/` & `art/process_storybook_backdrops.ps1`):**
  - [ ] Paint a Vibrant Lineless Cozy Gouache master under `art/backdrops/<id>_master.png` and pack it into `Textures/backdrops_storybook.tga` (`256×256` tiles with `2px` edge-clamped gutters) via `art/process_storybook_backdrops.ps1`.
- **Code & Data:**
  - [ ] Add backdrop ID to `AzerotchiBackdropId` in `src/Types.lua`.
  - [ ] Register in `Assets.BACKDROP_CELLS` and `Assets.BACKDROP_CATALOG` (`src/Core/Assets.lua`).
  - [ ] If outdoor: add to `Environment.OUTDOOR_BACKDROPS` (and `FIREFLY_BACKDROPS` if appropriate) in `src/World/Environment.lua` so day/night lighting & weather apply automatically.
  - [ ] Map `uiMapID`s and zone names in `src/World/Biomes.lua`.
- **Tests & Docs:**
  - [ ] Add zone/map resolution and backdrop discovery tests in `tests/World.tests.lua`.
  - [ ] Update `CHANGELOG.md` and attach a rendered QA preview PNG to the PR description (without adding one-off files to `art/gallery/`).

---

## 5. Adding a New Milestone (Visible or Hidden)

- **Code & Data:**
  - [ ] Add any new stat counter key to `AzerotchiPetStats` in `src/Types.lua`.
  - [ ] Register in `Milestones.CATALOG` (`src/Core/Milestones.lua`) with a Classic WoW `rarity` (`poor`..`legendary`), optional `hidden = true`, `iconOverlay` / `cosmetic` / `rewardSpeciesId`, and `statKey` or `evaluator`.
  - [ ] Wire event subscription in `Milestones.RegisterSubscribers()` (guarding all WoW payloads with `POBCore.Safe`).
- **Tests & Docs:**
  - [ ] Update total / visible / hidden milestone counts and `MilestonesUI` scroll bounds in `tests/World.tests.lua`.
  - [ ] Add unlock & progress assertions (and concealed-until-discovered assertions if `hidden = true`).
  - [ ] Update `CHANGELOG.md`.

---

## 6. Adding a New World Reaction / Scene

- **Code & Data:**
  - [ ] Register in `Assets.REACTIONS` (`src/Core/Assets.lua`) with explicit `priority`, `duration` (`0` = persistent), and `overlayMode` (`"corner"`, `"worn"`, or `"scene"`).
  - [ ] Remember: `overlayMode = "scene"` reactions are automatically skipped on `RoamUI` (`isShellOnlyReaction`) so roaming pets never drag stationary props across UI perches.
  - [ ] Guard all WoW API / event values with `POBCore.Safe` (`IsSecret`, `TryString`, `TryNumber`, `TryBool`) before branching or indexing.
  - [ ] For automatic ambient SFX, add a per-cue cooldown in `Sound.CUE_COOLDOWNS` (`src/Core/Sound.lua`) and respect `quietInCombat`.
- **Tests & Docs:**
  - [ ] Add unit tests covering trigger, duration/expiry, secret-value safety, and `RoamUI` behavior in `tests/World.tests.lua`.
  - [ ] Update `CHANGELOG.md`.

---

## 7. Storybook Species & Paperdoll QA Gate (#461)

Whenever adding or updating a Storybook companion species (`art/rigs/<id>.json` / `Species/<id>/sprite_storybook.tga`), wearable cosmetic, or worn reaction overlay, run the automated **3-stage Storybook QA Gate** before opening a PR so alignment/clipping bugs never reach manual in-game testing:

- [ ] **1. Automated Pixel-Geometry & Socket Gate (must exit 0 with 0 warnings):**
  ```powershell
  .\addons\Azerotchi\art\bake_storybook_sheet.ps1 -Config .\addons\Azerotchi\art\rigs\<id>.json -Verify
  .\addons\Azerotchi\art\verify_storybook_qa.ps1 -StrictWarnings
  ```
  Verifies `2px` transparent gutters, zero `#FF00FF` chroma pockets or `#808080` mannequin residue, zero bottom/top/side gutter guillotining across all `160` cells (`sleep`, `death`, `happy`, `fly_side`, etc.), single connected body silhouette per pose, seamless idle-variant loop boundaries (`f1`/`f4` matching neutral `idle`), `crown` skull contact & horizontal centering, projected eyewear lens landing on painted eye pupils, and `neck`/`hull` body contact.
- [ ] **2. High-Zoom (`216px` / `176px`) Macro Canary & Full Wardrobe Audit Sheets:**
  ```powershell
  .\addons\Azerotchi\art\render_paperdoll_qa.ps1 -Species <id> -ShowSockets -CanaryOutput <scratch>\canary_<id>.png -AuditDir <scratch>\audit_<id>
  ```
  Renders Baby & Adult across all 4 Wardrobe rotation angles (`Front`, `Right`, `Back`, `Left`), `fly_side`, `sleep`, and worn travel/combat reactions (`swimming` snorkel, `flight` goggles, `boat` hull, combat helms), plus a 20-row bare cell-wall inspection sheet.
- [ ] **3. Independent Blind Art QA Critic Subagent Pass:**
  Pass the macro `canary_<id>.png`, `wearables_p1..p4.png`, and `bare_20rows.png` sheets to a fresh `research` subagent (`MediaResolution: "high"`) with no authoring context to audit hat seating, eye/goggle coverage, scarf neck wrap, rowboat fit, and frame-to-frame silhouette continuity, fixing all High/Medium findings before committing.

---

## 8. Pre-PR Verification (Every Change)

- [ ] `.\scripts\test.ps1` exits 0 (TOC checks, Lua 5.1 compile checks, all unit tests pass).
- [ ] `.\scripts\lint.ps1` exits 0 (0 LuaLS warnings/errors).
- [ ] `.\addons\Azerotchi\art\verify_storybook_qa.ps1 -StrictWarnings` exits 0 when touching Storybook sprites, rigs, or atlases.
- [ ] `## Version:` in `src/Azerotchi.toc` is untouched unless explicitly approved by the human developer.
- [ ] Visual QA preview attached to the PR description for art/UI changes (`art/gallery/` updated only via `art/build_gallery.mjs` when CurseForge showcase assets change); HTML soundboard auditioned for new SFX.
