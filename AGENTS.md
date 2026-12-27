# WoW: Forever Addon Development Guide (AI Agent Rules)

This repository develops addons for **World of Warcraft: Forever** (codename *Camelot*).

## Target Client Facts

- **Product / Flavor folder:** `wowf` / `_forever_\Interface\AddOns\`
- **Interface version:** `16001` (client patch `1.60.1`, build `70790`)
- **Flavor TOC suffix:** `_Camelot.toc` (optional; standard `<AddonName>.toc` works, and `<AddonName>_Camelot.toc` is preferred if a flavor-specific TOC is needed)
- **Lua runtime:** Lua 5.1 semantics (`unpack`, `bit.*`, `local addonName, ns = ...`). Do **not** use Lua 5.2+ features (`goto`, `table.unpack`, `//`, bitwise operators).

## Critical Engine Gotchas (Read Before Writing Any Addon Code)

WoW: Forever runs the **modern 12.0 (Midnight) engine** while reporting a **Classic** `WOW_PROJECT_ID` and Classic-era interface (`16001`). That mismatch breaks naive Classic/Retail assumptions:

1. **Modern APIs replace removed Classic globals:**
   - Do **not** assume legacy Classic globals exist. Functions such as `GetSpellInfo`, `GetContainerItemInfo`, `UnitAura`, and events like `UNIT_HEALTH_FREQUENT` are removed or replaced.
   - Use modern namespaces: `C_Spell`, `C_Container`, `C_UnitAuras`, `C_AddOns`, `C_Timer`, `C_ChatInfo`, `C_CVar`, `UNIT_HEALTH`, etc.
   - Always verify an API against the local client dump (`docs/api.json`) before using it.

2. **Secret Values (12.0 / Midnight combat restrictions):**
   - Certain combat, threat, health, aura, cooldown, power, and unit-name values can be returned as **secret values**.
   - Addon code **cannot** branch on (`if v then`), compare (`v > 0`), perform arithmetic on, or use a secret value as a table key — doing so throws a Lua error at runtime.
   - Guard potentially secret returns with `issecretvalue(v)` or `hasanysecretvalues(...)`.
   - Check in advance with `C_Secrets.Should*BeSecret(...)` (e.g., `C_Secrets.ShouldUnitThreatStateBeSecret`, `C_Secrets.ShouldUnitHealthMaxBeSecret`, etc.).
   - Example patterns from real Forever addons:
     - `UnitDetailedThreatSituation` values can be secret; fall back to coarse 0–3 aggro state via `UnitThreatSituation` when readable.
     - `UnitName` can be secret during encounters; match boss encounters via `ENCOUNTER_START` / `ENCOUNTER_END` + `IsEncounterInProgress()` instead of indexing tables by unit name.

3. **Modern-engine detection:**
   - Never check `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE` to gate modern/secret-safe code paths — WoW: Forever uses a Classic project ID, so that check evaluates to `false`.
   - Probe `issecretvalue ~= nil` (or feature-detect the specific `C_*` function directly) instead.

## Verifying the Live WoW: Forever API (Do Not Guess!)

This workspace includes an offline snapshot of the live WoW: Forever client's `APIDocumentation` (sourced from `Atraeau/WoW-Addons`, covering 410 systems, 6,621 functions, 1,816 events, 801 tables/enums, 1,878 console commands/CVars, and all globals):

- **Machine-readable API dump:** `docs/api.json` (gitignored; run `.\scripts\query-api.ps1 -Update` if missing on a fresh clone)
- **LuaLS type annotations:** `types/WowForeverAPI.lua` (gitignored; LuaCATS signatures, enums, and structs — loaded automatically by LuaLS via `.luarc.json`)
- **Upstream live reference:**
  - Browsable docs: `https://atraeau.github.io/WoW-Addons/` (e.g. `#C_Secrets`)
  - Raw JSON: `https://atraeau.github.io/WoW-Addons/api.json`

### Local Query Helper (`scripts/query-api.ps1`)

Use `scripts/query-api.ps1` to look up exact WoW: Forever APIs offline:

```powershell
# Search functions, events, tables, and globals
.\scripts\query-api.ps1 -Search "Threat"

# Inspect a full namespace (functions, events, tables/enums)
.\scripts\query-api.ps1 -Namespace C_Secrets
.\scripts\query-api.ps1 -Namespace C_Spell

# Check whether a global function or namespace exists on Forever
.\scripts\query-api.ps1 -Global GetSpellInfo
.\scripts\query-api.ps1 -Global C_UnitAuras

# Search console commands and CVars
.\scripts\query-api.ps1 -Cvar scriptErrors

# Show snapshot build/interface metadata
.\scripts\query-api.ps1 -Meta

# Refresh docs/api.json and types/WowForeverAPI.lua after a client update
.\scripts\query-api.ps1 -Update
```

### Offline Spell DB2 Reference (`docs/db2/SpellName.csv` & `scripts/query-spells.ps1`)

The repository also commits a lightweight WoW: Forever (`wowf`) `SpellName` DB2 CSV exported from [Wago.tools](https://wago.tools/db2) (`docs/db2/SpellName.csv`, with build/date provenance in `docs/db2/metadata.json`) so addons can match buffs, debuffs, and spells by canonical numeric `spellId` instead of fragile localized string-contains checks:

```powershell
# Show committed DB2 build, interface, snapshot date, and row count
.\scripts\query-spells.ps1 -Meta

# Search WoW: Forever spells offline by name or regex
.\scripts\query-spells.ps1 -Search "Campfire"
.\scripts\query-spells.ps1 -Search "^(Food|Drink)$" -Regex

# Look up specific spell IDs
.\scripts\query-spells.ps1 -Id 7353, 1229739, 1229741

# Refresh docs/db2/SpellName.csv and docs/db2/metadata.json to the latest wowf build
.\scripts\query-spells.ps1 -Update
```

## Workspace Structure & Workflow

- **Addons:** Each addon lives in `addons/<AddonName>/` with a `README.md` and `CHANGELOG.md` (Keep a Changelog format) at its root, runtime files inside `addons/<AddonName>/src/` (containing `<AddonName>.toc` with `## Interface: 16001`, `## Category: P-OB`, and `## IconTexture: Interface\AddOns\<AddonName>\icon.tga` copied from `assets/placeholder-icon.tga`), and unit tests inside `addons/<AddonName>/tests/**/*.tests.lua`. When creating or updating an addon, keep its `README.md`, `CHANGELOG.md` (under `## [Unreleased]`), and the root `README.md` Addons table up to date.
- **Shared embedded libraries (`libs/`):** Reusable cross-addon libraries (such as `libs/POBUI/` for the shared theme palette and widget primitives) live under `libs/<LibName>/` with version-guarded globals, `Types.lua` for LuaLS, and unit tests in `libs/<LibName>/tests/`. Addons consume a library by listing `Libs\<LibName>\<File>.lua` in their `.toc`; `scripts/install.ps1` automatically links (or copies) `addons/<AddonName>/src/Libs/<LibName>` (gitignored), `scripts/package.ps1` bundles the referenced files into standalone release `.zip`s, and `scripts/test.ps1` / `scripts/lint.ps1` validate and type-check `libs/` automatically.
- **Addon README tone:** Addon `README.md` files are written for end players, not developers or LLMs. Describe what the addon does and how to use it in plain language (what you see and can do), grouped by task. Do not mention UI implementation details (scrollbars, frame names, textures), WoW API/function names, internal file layouts, SavedVariables keys, or test/lint tooling; keep brief install steps for players and link to the repo `README.md`/`AGENTS.md` for developer details. Keep it concise and avoid exhaustive option dumps.
- **Private addon state & types:** Use `local addonName, ns = ...` at the top of addon `.lua` files to share state across files without polluting `_G`. Add a `---@meta` `Types.lua` (excluded from the `.toc`) with LuaCATS classes for `ns` and SavedVariables, and annotate `---@type string, <Addon>NS` so LuaLS resolves all types without `Lua.diagnostics.globals`.
- **Slash commands:** Register `_G["SLASH_<KEY>1"] = "/cmd"` and `SlashCmdList["<KEY>"] = function(msg) ... end` (assigning through `_G` avoids needing `SLASH_*` entries in `diagnostics.globals`).
- **Dev Container (`.devcontainer/`):** The repository includes an Ubuntu 26.04 LTS Dev Container preinstalled with `pwsh`, `lua5.1`, `lua-language-server`, Ketho's WoW API annotations (`/opt/wow-api/Annotations/Core`, exported via `WOW_API_ANNOTATIONS_DIR`), `wowlua` (plus Mesa `lavapipe` for headless `scripts/wowlua-screenshot.ps1` and `scripts/wowlua-check.ps1`), Node.js 22+, `git`, and `gh`, with port `4173` forwarded for `@wowlua/web`. It mounts only the workspace (never the host WoW client folder) and runs `.devcontainer/post-create.sh` to enable `.githooks` and bootstrap `docs/api.json` / `types/WowForeverAPI.lua`. Run `.\scripts\install.ps1 -All` once on the Windows host so NTFS junctions link `_forever_\Interface\AddOns\` into the workspace — edits inside the container then appear live on `/reload` (only re-run host `install.ps1` when adding a brand-new addon or new `Libs/` dependency).
- **Installing / testing locally:**
  ```powershell
  .\scripts\install.ps1 <AddonName>        # Junction-link addons/<AddonName>/src into _forever_\Interface\AddOns\<AddonName>
  .\scripts\install.ps1 -All               # Junction-link all addons
  .\scripts\uninstall.ps1 <AddonName>      # Remove an installed addon (or -All)
  .\scripts\install.ps1 -List              # List addons in this repo
  .\scripts\test.ps1                       # Run TOC checks, Lua 5.1 compile checks, and all addon tests
  .\scripts\lint.ps1                       # Run LuaLS diagnostics across addons/ (must exit with 0 warnings)
  .\scripts\wowlua-sandbox.ps1 -Addon <Name> # Launch the local 60 FPS browser sandbox & Admin Console (@wowlua/web)
  git config core.hooksPath .githooks      # Enable the pre-commit hook (runs test.ps1 + lint.ps1 on staged addon changes)
  ```
- **GitHub PR & Issue workflows (`gh`):**
  - **Attaching screenshots/videos:** Use `gh`'s native `--attach "<path>#<alt text>"` flag on `gh pr create/edit/comment/review` and `gh issue create/edit/comment` (supported in `gh` v2.99+; repeats for multiple files and rewrites matching local Markdown image paths in-place; see `.agents/skills/gh-attach/SKILL.md`).
  - **Resolving PR review threads:** Use `.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1` (wraps `gh api graphql` using existing `gh` auth; see `.agents/skills/gh-pr-threads/SKILL.md`): list unresolved threads (`-Pr <N>` or auto-detected from current branch), reply + resolve (`-Reply <PRRT_...> -Body "..." -AndResolve`), resolve specific IDs (`-Resolve <id1>,<id2>`), or resolve all (`-ResolveAll`, supports `-DryRun`).
- **In-game debug commands:**
  - `/reload` — reload Lua edits (new files or `.toc` changes require restarting the client)
  - `/console scriptErrors 1` — display Lua errors in-game
  - `/dump select(4, GetBuildInfo())` — confirm the live `## Interface:` number

## Versioning & Releases (Requires Explicit Human Consent)

- **Never bump `## Version:` in any `.toc` file, cut a versioned heading (e.g. `## [0.6.0]`) in `CHANGELOG.md`, create release git tags, or run `scripts/release.ps1` without `-DryRun` unless the human developer explicitly requests and approves it.**
- Pushing a `## Version:` change in `addons/<AddonName>/src/<AddonName>.toc` to `main` automatically triggers `.github/workflows/release.yml` to tag and publish a public GitHub Release (using the matching version section in `addons/<AddonName>/CHANGELOG.md` as release notes, falling back to git commits if none is found).
- To opt an addon out of push-triggered auto-releases (e.g. for new/WIP addons before their first public release), add `## X-AutoRelease: false` to `addons/<AddonName>/src/<AddonName>.toc`. `scripts/release.ps1` skips it during automatic push checks while still allowing explicit manual releases (`-AddonName <AddonName>` / `workflow_dispatch`).
- During normal feature work or bug fixes, document notable changes under `## [Unreleased]` in `addons/<AddonName>/CHANGELOG.md` and leave `## Version:` in the `.toc` untouched.
- Only after the human developer explicitly consents to cutting a release and confirms the target version:
  1. Promote the entries under `## [Unreleased]` in `addons/<AddonName>/CHANGELOG.md` into a new `## [<Version>] - YYYY-MM-DD` section (leaving an empty `## [Unreleased]` heading above it).
  2. Update `## Version: <Version>` in `addons/<AddonName>/src/<AddonName>.toc`.
  3. Optionally preview the generated release notes with `.\scripts\release.ps1 -AddonName <AddonName> -DryRun`.
