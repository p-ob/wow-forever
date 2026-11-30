# HelloWorld

A minimal starter addon for **World of Warcraft: Forever** (`Interface: 16001`) that prints a greeting on login and responds to slash commands.

## Features

- Prints `[helloworld] Hello, WoW Forever!` to chat when the player logs in (`PLAYER_LOGIN`).
- Provides slash commands to print a default or custom greeting on demand.

## Slash Commands

| Command | Behavior |
| --- | --- |
| `/hw` or `/helloworld` | Prints `[helloworld] Hello, WoW Forever!` |
| `/hw <name>` or `/helloworld <name>` | Prints `[helloworld] Hello, <name>!` |

## Installation

From the repository root:

```powershell
.\scripts\install.ps1 helloworld
```

To uninstall:

```powershell
.\scripts\uninstall.ps1 helloworld
```

Or copy `addons/helloworld/src` into `World of Warcraft\_forever_\Interface\AddOns\helloworld`.

## Files

- `src/helloworld.toc` — Addon metadata (`Interface: 16001`, `Category: P-OB`, `IconTexture`) and load list.
- `src/helloworld.lua` — Login event listener (`PLAYER_LOGIN`) and `/hw` / `/helloworld` slash command handler.
- `src/icon.tga` — 64×64 addon icon displayed in the in-game AddOns list.
- `tests/helloworld.tests.lua` — Lua 5.1 smoke test executed via `.\scripts\test.ps1`.
