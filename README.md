# WoW Forever Addons

A suite of addons for **World of Warcraft: Forever**.

## Project Structure

- `addons/<AddonName>/` — one folder per addon: `src/` (installable runtime files + `.toc`), `tests/` (unit tests), and a `README.md`.
- `.devcontainer/` — Dev Container definition (Ubuntu 26.04 LTS with PowerShell 7, Lua 5.1, LuaLS + WoW API annotations, `wowlua` + software Vulkan for headless screenshots, Node.js 22+, Git, GitHub CLI) for isolated Linux development.
- `scripts/` — install/uninstall, test runner, packager/release, and offline API query tooling.
- `assets/` — shared assets (e.g. the addon icon).
- `AGENTS.md` — development guide and engine gotchas for WoW: Forever.

## Addons

| Addon | Description | Slash Commands |
| --- | --- | --- |
| [`Banker`](addons/Banker/README.md) | Lightweight bank helper that shows `In Bank` and `In Guild Bank` counts on item tooltips and adds a one-click **Deposit Matching** button to your bank. | `/banker`, `/banker deposit`, `/banker help` |
| [`Harvester`](addons/Harvester/README.md) | Profession-aware gathering helper for Mining, Herbalism, and Fishing with auto-recorded World Map & Minimap pins, farming route loops, an on-screen rotating waypoint HUD, centered FarmHUD overlay, and node sharing. | `/hv`, `/harvester` |
| [`Squawker`](addons/Squawker/README.md) | Modern chat replacement for WoW with persistent message history, organized channels, DMs & Battle.net whispers, Social hub (Friends & Guild), party & raid tools (roster, loot rolls, combat stats, MVP awards, voice), and server chat analytics. | `/squawk`, `/squawk settings`, `/squawk whatsnew`, `/squawk reset`, `/squawk help` |
| [`Commander`](addons/Commander/README.md) | Role-aware combat HUD with secret-safe threat meter, pack aggro tracker, tank/healer buff watchdog, healer/tank watch, and dispel alerts built for WoW: Forever. | `/commander`, `/cmd` |
| [`Azerotchi`](addons/Azerotchi/README.md) | Cozy WoW-native pocket companion (17 species + Mystery Egg) that hatches from Egg to Adult alongside your adventures, reacts to combat, crafting, travel & holidays, plays spontaneously with unlockable toys, hosts ambient friend visits, and roams your UI. | `/azerotchi`, `/tchi` |
| [`Scrivener`](addons/Scrivener/README.md) | Lifetime, character, and session stats ledger tracking everything from kills, deaths, and gold flow to jumps, hearthstones, emotes, and time per zone. | `/scriv`, `/scrivener` |

## Installation & Local Development

WoW Forever loads addons from the `_forever_\Interface\AddOns\` directory inside your World of Warcraft installation (typically `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`).

### Using the Install Script (Recommended)

Use [`scripts/install.ps1`](scripts/install.ps1) to install addons into WoW Forever. By default it creates a **directory junction** pointing directly at `addons/<AddonName>/src`, so edits in this repo take effect immediately in-game with `/reload` without shipping test files or READMEs into WoW's `AddOns/` folder:

```powershell
# Link a single addon (default: directory junction)
.\scripts\install.ps1 Banker

# Link all addons in addons/
.\scripts\install.ps1 -All

# Copy files instead of creating a junction
.\scripts\install.ps1 Banker -Copy

# Replace an existing installation
.\scripts\install.ps1 Banker -Force

# Uninstall an addon (or all addons)
.\scripts\uninstall.ps1 Banker
.\scripts\uninstall.ps1 -All

# List available addons in this repo
.\scripts\install.ps1 -List
```

#### Custom WoW Forever Location

The script automatically looks for your WoW Forever installation via the Windows registry and common paths across local drives. If yours is in a custom location, you can override it with `-AddOnsDir` (accepts the `AddOns` folder, `_forever_` folder, or WoW root folder) or set the `WOW_FOREVER_ADDONS_DIR` environment variable:

```powershell
.\scripts\install.ps1 Banker -AddOnsDir "D:\Games\World of Warcraft\_forever_\Interface\AddOns"

# Or set once for your session / user environment
$env:WOW_FOREVER_ADDONS_DIR = "D:\Games\World of Warcraft\_forever_\Interface\AddOns"
.\scripts\install.ps1 Banker
```

Standard PowerShell switches like `-WhatIf` and `-Verbose` are also supported.

> **Note (PowerShell Execution Policy):** If Windows blocks running `.ps1` scripts, either enable local scripts once with `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`, or invoke the script with:
>
> ```powershell
> powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1 Banker
> ```

### Manual Installation

If you prefer not to use the script, you can copy `addons\<AddonName>\src` into `World of Warcraft\_forever_\Interface\AddOns\<AddonName>`.

### Dev Container (Isolated Development)

The repository includes a [Dev Container](.devcontainer/devcontainer.json) (Ubuntu 26.04 LTS) preloaded with **PowerShell 7 (`pwsh`)**, **Lua 5.1**, **LuaLS (`lua-language-server`)**, **Ketho's WoW API annotations**, **`wowlua`** (with Mesa `lavapipe` for headless UI screenshots and static checks), **Node.js 22+**, **Git**, and **GitHub CLI (`gh`)**. On creation, it automatically enables `.githooks` and downloads `docs/api.json` and `types/WowForeverAPI.lua` if missing, and forwards port `4173` for the `@wowlua/web` browser sandbox.

**Live in-game testing without mounting your WoW folder:**
1. On your Windows host, run `.\scripts\install.ps1 -All` once. This creates NTFS directory junctions from `_forever_\Interface\AddOns\<AddonName>` directly to `addons/<AddonName>/src` inside your workspace.
2. Open the workspace in the Dev Container (VS Code / Antigravity **Reopen in Container**). The container only mounts the repository — it never accesses your WoW installation directory.
3. Edits made inside the container immediately appear in WoW: Forever on `/reload`. You only need to re-run `.\scripts\install.ps1 -All` on the Windows host when adding a brand-new addon or a new shared `Libs/` dependency.

Inside the container, run the standard tooling with `pwsh`:

```bash
pwsh ./scripts/test.ps1
pwsh ./scripts/lint.ps1
pwsh ./scripts/wowlua-check.ps1 -Addon Azerotchi
pwsh ./scripts/package.ps1 -All
pwsh ./scripts/wowlua-sandbox.ps1 -Addon Azerotchi -NoOpen
```

## Running Tests

Use [`scripts/test.ps1`](scripts/test.ps1) to validate `.toc` file lists (including checking for orphaned `src/*.lua` files), scan for Lua 5.1 / WoW: Forever engine incompatibilities, compile every addon `src/*.lua` file under real Lua 5.1 (catching syntax errors and WoW's 60-upvalue / 200-local limits before `/reload`), and run every `addons/*/tests/**/*.tests.lua` unit test suite:

```powershell
# Run all checks and unit tests
.\scripts\test.ps1

# Target a single addon and/or filter by suite or test name
.\scripts\test.ps1 -Addon Squawker -Filter "Retention"

# Compact output (failures + summary only)
.\scripts\test.ps1 -Quiet

# Also run headless LuaLS diagnostics (requires lua-language-server on PATH)
.\scripts\test.ps1 -TypeCheck
```

**Prerequisite:** a Lua 5.1 interpreter on `PATH`, named `lua5.1`, `lua51`, `luajit`, or a `lua` whose `-v` reports 5.1. Examples:

- **Debian/Ubuntu:** `sudo apt-get install lua5.1`
- **macOS (Homebrew):** `brew install luajit`
- **Windows:** run `.\scripts\install-lua.ps1` — downloads the official [LuaBinaries](https://luabinaries.sourceforge.net/) 5.1.5 Win64 build (same Lua version CI uses) to `%LOCALAPPDATA%\Programs\Lua51` and adds it to your user `PATH` (no admin needed). Note: `winget install lua` installs Lua 5.4, which `test.ps1` won't use.

Run it with `pwsh ./scripts/test.ps1` on Linux/macOS.

### Continuous Integration & Automated Releases

- [`.github/workflows/test.yml`](.github/workflows/test.yml) runs `scripts/test.ps1` on `ubuntu-latest` for pushes to `main` and pull requests that touch `addons/**`, `scripts/**`, or the workflow itself. It can also be triggered manually from the Actions tab.
- [`.github/workflows/release.yml`](.github/workflows/release.yml) automatically tags and publishes a GitHub Release whenever a `.toc` file's `## Version:` is bumped on `main` (e.g. `Squawker-v0.5.0`), gating on `scripts/test.ps1`, attaching the packaged `.zip` from `scripts/package.ps1`, and pulling release notes from the matching `## [<Version>]` section in `addons/<AddonName>/CHANGELOG.md` (falling back to commits touching that addon if no matching changelog entry exists). To prevent an addon from auto-releasing on push to `main` (for example, while it is still a work in progress), add `## X-AutoRelease: false` to its `.toc` file — manual releases via **Actions → Release → Run workflow** or `.\scripts\release.ps1 -AddonName <AddonName>` still work, and removing that line re-enables auto-releases. You can preview any release locally with `.\scripts\release.ps1 -AddonName Squawker -DryRun`.

## Useful In-Game Commands

- `/reload` — Reload the UI after editing `.lua` files (adding new files or editing `.toc` requires restarting the client).
- `/console scriptErrors 1` — Display Lua errors in-game while developing.
- `/dump select(4, GetBuildInfo())` — Print your client's exact `## Interface:` number to keep `.toc` files up to date.
