# WoW Forever Addons

A suite of addons for **World of Warcraft: Forever**.

## Project Structure

```text
.
├── addons/
│   ├── Yapper/
│   │   ├── README.md
│   │   ├── src/
│   │   │   ├── Yapper.toc
│   │   │   ├── Constants.lua
│   │   │   ├── Util.lua
│   │   │   ├── Actions.lua
│   │   │   ├── Events.lua
│   │   │   ├── Slash.lua
│   │   │   ├── Types.lua
│   │   │   ├── icon.tga
│   │   │   ├── Store/
│   │   │   │   ├── Analytics.lua
│   │   │   │   ├── Chat.lua
│   │   │   │   ├── Core.lua
│   │   │   │   ├── Party.lua
│   │   │   │   └── Settings.lua
│   │   │   └── UI/
│   │   │       ├── ChatWindow.lua
│   │   │       ├── CopyDialog.lua
│   │   │       ├── DetailDrawer.lua
│   │   │       ├── MainWindow.lua
│   │   │       ├── MinimapButton.lua
│   │   │       ├── PartyWindow.lua
│   │   │       ├── SettingsWindow.lua
│   │   │       └── Widgets.lua
│   │   └── tests/
│   │       ├── test_store.lua
│   │       └── test_util.lua
│   └── helloworld/
│       ├── README.md
│       ├── src/
│       │   ├── helloworld.toc
│       │   ├── helloworld.lua
│       │   └── icon.tga
│       └── tests/
│           └── test_helloworld.lua
├── assets/
│   └── p-ob-icon.tga
├── scripts/
│   ├── lib/
│   │   ├── WoWForever.psm1
│   │   ├── run_tests.lua
│   │   └── wow_mock.lua
│   ├── install.ps1
│   ├── uninstall.ps1
│   ├── query-api.ps1
│   └── test.ps1
├── AGENTS.md
└── README.md
```

## Addons

| Addon | Description | Slash Commands |
| --- | --- | --- |
| [`Yapper`](addons/Yapper/README.md) | Persistent chat analytics (**Yapper - Analytics**) and a dedicated two-pane chat client (**Yapper - Chat**) for channels, DMs, and live/archived party threads. | `/yap`, `/yap chat`, `/yap settings` |
| [`helloworld`](addons/helloworld/README.md) | Minimal starter addon that prints a greeting on login and via slash command. | `/hw`, `/helloworld` |

## Installation & Local Development

WoW Forever loads addons from the `_forever_\Interface\AddOns\` directory inside your World of Warcraft installation (typically `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`).

Each folder inside `addons/` is an individual addon with its installable runtime files in `src/` (containing `<AddonName>.toc`) and unit tests in `tests/`.

### Using the Install Script (Recommended)

Use [`scripts/install.ps1`](scripts/install.ps1) to install addons into WoW Forever. By default it creates a **directory junction** pointing directly at `addons/<AddonName>/src`, so edits in this repo take effect immediately in-game with `/reload` without shipping test files or READMEs into WoW's `AddOns/` folder:

```powershell
# Link a single addon (default: directory junction)
.\scripts\install.ps1 helloworld

# Link all addons in addons/
.\scripts\install.ps1 -All

# Copy files instead of creating a junction
.\scripts\install.ps1 helloworld -Copy

# Replace an existing installation
.\scripts\install.ps1 helloworld -Force

# Uninstall an addon (or all addons)
.\scripts\uninstall.ps1 helloworld
.\scripts\uninstall.ps1 -All

# List available addons in this repo
.\scripts\install.ps1 -List
```

#### Custom WoW Forever Location

The script automatically looks for your WoW Forever installation via the Windows registry and common paths across local drives. If yours is in a custom location, you can override it with `-AddOnsDir` (accepts the `AddOns` folder, `_forever_` folder, or WoW root folder) or set the `WOW_FOREVER_ADDONS_DIR` environment variable:

```powershell
.\scripts\install.ps1 helloworld -AddOnsDir "D:\Games\World of Warcraft\_forever_\Interface\AddOns"

# Or set once for your session / user environment
$env:WOW_FOREVER_ADDONS_DIR = "D:\Games\World of Warcraft\_forever_\Interface\AddOns"
.\scripts\install.ps1 helloworld
```

Standard PowerShell switches like `-WhatIf` and `-Verbose` are also supported.

> **Note (PowerShell Execution Policy):** If Windows blocks running `.ps1` scripts, either enable local scripts once with `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`, or invoke the script with:
>
> ```powershell
> powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1 helloworld
> ```

### Manual Installation

If you prefer not to use the script, you can copy `addons\<AddonName>\src` into `World of Warcraft\_forever_\Interface\AddOns\<AddonName>`.

## Running Tests

Use [`scripts/test.ps1`](scripts/test.ps1) to validate `.toc` file lists, scan for Lua 5.1 incompatibilities, compile every addon `src/*.lua` file under real Lua 5.1 (catching syntax errors and WoW's 60-upvalue / 200-local limits before `/reload`), and run every `addons/*/tests/test_*.lua` unit test suite:

```powershell
.\scripts\test.ps1
```

**Prerequisite:** a Lua 5.1 interpreter on `PATH`, named `lua5.1`, `lua51`, `luajit`, or a `lua` whose `-v` reports 5.1. Examples:

- **Debian/Ubuntu:** `sudo apt-get install lua5.1`
- **macOS (Homebrew):** `brew install luajit`
- **Windows:** put a Lua 5.1 build (e.g. [LuaBinaries](https://luabinaries.sourceforge.net/) `lua51.exe` + `lua51.dll`) in a folder on your `PATH`.

Run it with `pwsh ./scripts/test.ps1` on Linux/macOS.

### Continuous Integration

[`.github/workflows/test.yml`](.github/workflows/test.yml) runs `scripts/test.ps1` on `ubuntu-latest` for pushes to `main` and pull requests that touch `addons/**`, `scripts/**`, or the workflow itself. It can also be triggered manually from the Actions tab.

## Useful In-Game Commands

- `/reload` — Reload the UI after editing `.lua` files (adding new files or editing `.toc` requires restarting the client).
- `/console scriptErrors 1` — Display Lua errors in-game while developing.
- `/dump select(4, GetBuildInfo())` — Print your client's exact `## Interface:` number to keep `.toc` files up to date.
