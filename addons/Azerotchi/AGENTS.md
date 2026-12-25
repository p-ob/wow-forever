# Azerotchi Development Checklists (AI Agent & Contributor Guide)

Use these checklists whenever adding new content or features to **Azerotchi** (in addition to the root [`AGENTS.md`](../../AGENTS.md) rules for Lua 5.1, 12.0 secret-value safety, and 0 LuaLS warnings).

---

## Core Design Rules

- **Non-verbal companions:** Never add speech bubbles or "talking pet" text. Companions communicate strictly through expressive pixel animations, reaction icons, and species voice clips (#353).
- **No auto-equipped holiday/cosmetic gear:** Companions only wear hats/cosmetics the player explicitly equips in the Wardrobe (out-of-combat or in-combat). Holiday hats unlock via seasonal milestones and are equipped optionally in Wardrobe (#351).
- **Shell-only diorama scenes:** Reactions with `overlayMode = "scene"` (campfire, dining bowls, crafting/gathering props) belong strictly inside the shell viewport and must never float onto `RoamUI` perches (#350).
- **Tasteful WoW tone:** Keep milestone titles and flavor grounded in Azeroth; pop-culture nods should be rare and subtle.
- **Visual & audio previews in PRs:** Every art or UI change should include a rendered preview PNG/GIF in `art/gallery/` embedded in the PR description. Every new SFX clip should be auditioned via a local HTML soundboard before committing.

---

## 1. Adding a New Companion Species

- **Art (`art/generate_assets.mjs`):**
  - [ ] Add an egg row in `buildEggs()` (`Textures/eggs.tga`, `128×512` = 16 rows max; expand sheet height + update `Assets.GetEggTexCoords` if exceeding 16).
  - [ ] Add palette entry to `SPECIES_PALETTES`.
  - [ ] Add **front-facing** head, body, legs/base, and unique details in `drawPetFrame` (do not skip the head branch!).
  - [ ] Add **side-profile** head/tail handling in `drawSideHead` and `drawPetSideWalkFrame` / `drawPetSideWorkFrame` / `drawPetSideSitFrame` / `drawPetSideFlyFrame`.
  - [ ] Add **back-view** handling in `drawPetBackFrame` (`idle_back`, row `12`) so the rotatable Wardrobe preview displays all 4 angles cleanly (#365).
  - [ ] Add a unique **dance** choreography in `drawPetDanceFrame` (`dance`, row `13`) and per-species `danceMotion` / `danceFps` in `Species.LIST` (#368).
  - [ ] Verify all **varied idle animations** (minimum **3** distinct idle behaviors: `idle_look` row `16`, `idle_stretch` row `17`, `idle_fidget` row `18`, `idle_groom` row `19` in `drawPetFrame`) render cleanly for both Baby and Adult, and that every idle variant starts (frame 0) and ends (frame 3) on the neutral `idle` pose for smooth, non-jarring transitions (#395).
  - [ ] Run `node addons/Azerotchi/art/generate_assets.mjs` and visually inspect both Baby and Adult frames (front + side + back + dance + idle variants) on a dark backdrop.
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
  - [ ] Update `CHANGELOG.md`, `README.md`, and render a gallery preview PNG in `art/gallery/`.

---

## 2. Adding a New Wearable Cosmetic (Casual or Combat)

- **Art (`art/generate_assets.mjs`):**
  - [ ] Draw the **front-facing** 32×32 sprite in `buildCosmetics()` (`Textures/cosmetics.tga`, cells `0..31`).
  - [ ] Draw the matching **right-facing side-profile** 32×32 sprite (`sideCell`, default `cell + 32` in cells `32..43`) so roaming companions walking left/right (`walk_side`) display the proper profile and mirror cleanly on `facing == -1` (#356).
  - [ ] Draw the matching **back-view** 32×32 sprite (`backCell`, default `cell + 44` in cells `44..55`) so the rotatable Wardrobe preview renders worn gear cleanly from behind (#365).
  - [ ] Run `node addons/Azerotchi/art/generate_assets.mjs` and visually inspect front (`idle`), side (`walk_side` facing right & left), and back (`idle_back`) placement.
- **Code & Data:**
  - [ ] Add cosmetic ID to `AzerotchiCosmeticId` in `src/Types.lua`.
  - [ ] Register the milestone + `cosmetic = { id, name, slot, cell, sideCell?, overlayX, overlayY, sideOverlayX?, sideOverlayY?, overlaySize }` in `src/Core/Milestones.lua`.
  - [ ] Confirm `Core/Animator.lua` never auto-equips it without player selection in Wardrobe.
- **Tests & Docs:**
  - [ ] Update milestone/cosmetic counts and icon atlas checks in `tests/World.tests.lua`.
  - [ ] Verify side-profile cell resolution and facing flip in `tests/Core.tests.lua` if using custom `sideCell` / `sideOverlayX`.
  - [ ] Update `CHANGELOG.md` and embed a gallery preview PNG in the PR.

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
  - [ ] Update `CHANGELOG.md` and embed a gallery preview PNG in the PR.

---

## 4. Adding a New Zone Backdrop / Biome

- **Art (`art/generate_assets.mjs`):**
  - [ ] Add a `128×128` tile in `buildBackdrops()` (`Textures/backdrops.tga`).
- **Code & Data:**
  - [ ] Add backdrop ID to `AzerotchiBackdropId` in `src/Types.lua`.
  - [ ] Register in `Assets.BACKDROP_CELLS` and `Assets.BACKDROP_CATALOG` (`src/Core/Assets.lua`).
  - [ ] If outdoor: add to `Environment.OUTDOOR_BACKDROPS` (and `FIREFLY_BACKDROPS` if appropriate) in `src/World/Environment.lua` so day/night lighting & weather apply automatically.
  - [ ] Map `uiMapID`s and zone names in `src/World/Biomes.lua`.
- **Tests & Docs:**
  - [ ] Add zone/map resolution and backdrop discovery tests in `tests/World.tests.lua`.
  - [ ] Update `CHANGELOG.md` and embed a gallery preview PNG in the PR.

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
- [ ] Gallery preview PNG/GIF attached for art/UI changes; HTML soundboard auditioned for new SFX.
