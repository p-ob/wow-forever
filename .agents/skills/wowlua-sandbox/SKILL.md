---
name: wowlua-sandbox
description: >-
  Launch and use the local interactive WoW: Forever (camelot) browser sandbox and
  Admin Console (`scripts/wowlua-sandbox.ps1`) powered by `@wowlua/web`. Use whenever
  the human wants to interactively test an addon, preview real-time animations,
  simulate combat/world/time-skip events, test social/peer chat or `CHAT_MSG_ADDON`
  messages, or live-reload addon edits without launching the WoW client.
---

# WoW: Forever Interactive Sandbox (`wowlua-sandbox`)

`sandbox/` is a local, zero-build browser sandbox backed by `@wowlua/web` (the WebAssembly build of `wowlua`'s `camelot` emulated client). It renders addons at **60 FPS** on a WebGPU/WebGL2 `<canvas>` with native mouse/keyboard input and an **Admin Console** sidebar for simulating WoW events, time skips, and peer players.

## Launching the Sandbox for the Human

> [!IMPORTANT]
> On Windows, a local HTTP server started inside the terminal sandbox is **not** reachable from the user's browser. When starting the sandbox so the human can open it, always run `scripts/wowlua-sandbox.ps1` with `BypassSandbox: true` and `IsDaemon: true` (and `-NoOpen` if you want to hand them the link or open it separately).

```powershell
# Launch for a specific addon (auto-installs @wowlua/web on first run)
.\scripts\wowlua-sandbox.ps1 -Addon Azerotchi -NoOpen

# Custom port or serving addons from another worktree
.\scripts\wowlua-sandbox.ps1 -Addon Azerotchi -Port 4174 -RepoRoot "C:\path\to\worktree" -NoOpen
```

Then give the human the clickable URL:
- `http://127.0.0.1:4173/?addon=Azerotchi` (replace `Azerotchi` with the active addon)

### Live Development Loop with the Human

- **Auto-Reload on save:** The sandbox watches `addons/<Addon>/src/` and `libs/` over Server-Sent Events (`/api/addon/<Name>/watch`). While the sandbox is running, any Lua or `.tga` texture edits you make automatically reload in the human's browser within ~200 ms.
- **Zero repo pollution:** `sandbox/server.mjs` synthesizes `wowlua.json` and a lightweight font/chat shim (`src/_sandbox_boot.lua`) in memory. Never commit `wowlua.json` or `.wowlua` files into `addons/<Addon>/`.

## What the Admin Console Can Simulate

Guide the human to the right tab in the right-hand **Admin Console** when testing updates:

1. **Top Bar & Slash Bar:**
   - Switch addons, trigger manual **Reload**, toggle **Auto-Reload**, toggle **2-Player Split** (runs **Player A (`Hero-Camelot`)** and **Player B (`Elara-Camelot`)** side-by-side in separate Web Workers, auto-links them in a party, and automatically bridges `C_ChatInfo.SendAddonMessage` ↔ `CHAT_MSG_ADDON` between them), download a **2x PNG Screenshot**, optionally **Load Blizzard UI** (`camelot` FrameXML, cached in browser), or **Link WoW Folder** (Chrome/Edge local folder picker for real WoW textures & fonts).
   - Run slash commands (`/tchi status`, `/tchi adopt gryphon Pip`, `/tchi feed`, `/squawk`, etc.) with one-click chips per addon. In 2-Player Split mode, use the **Target** dropdown (or click either canvas) to aim commands, time skips, world triggers, and Lua at Player A, Player B, or Both.
2. **Time & World tab:**
   - **Animation & Clock:** Pause/Resume, **Step 1 Frame** (`16.7ms`), speed (`0.25x`–`4x`), and instant virtual time skips (`+5m`, `+15m`, `+1h`, `+6h`, `+24h` via `mock.advanceTime`) to test hatching, evolution, cooldowns, and decay.
   - **World Triggers:** Enter/Leave Combat, Boss Kill (`ENCOUNTER_START` + `ENCOUNTER_END`), Level Up, Player Death/Resurrect, Resting (Inn), Weather, Time of Day, and a **Fire Custom Game Event** launcher.
3. **Social / Peer tab:**
   - **Peer Chat & Emotes:** Fire incoming `CHAT_MSG_PARTY`, `WHISPER`, `GUILD`, `SAY`, `YELL`, or `EMOTE` (`/pet`, `/wave`, `/cheer`, `/dance`) from a simulated player (`Elara-Camelot`).
   - **Addon Comms (`CHAT_MSG_ADDON`):** Inject arbitrary prefix/channel/sender/payload messages via `mock.receiveAddonMessage(...)`.
   - **Group & Guild:** Form a 5-player party, leave party, join guild, or trigger a loot roll.
   - **Outbound Addon Messages:** Inspect everything the addon sent via `C_ChatInfo.SendAddonMessage` (`mock.sentAddonMessages()`) with one-click **Echo as Peer** loopback testing.
4. **Lua / Mock tab:**
   - Live Lua REPL executing inside `wowlua`'s `world(...)` context (access to `mock` and all addon globals/SavedVariables) plus quick-inspect snippets.

## Choosing Between `wowlua-sandbox`, `wowlua-screenshot`, and `wowlua-audit`

| Goal | Skill / Tool |
|---|---|
| Interactive human testing, live 60 FPS animations, peer/event simulation | `wowlua-sandbox` (`scripts/wowlua-sandbox.ps1`) |
| Headless PNG capture for agent visual inspection or PR screenshots | `wowlua-screenshot` (`scripts/wowlua-screenshot.ps1`) |
| Static analysis for Lua footguns, API fields, or 12.0 secret guards | `wowlua-audit` (`scripts/wowlua-check.ps1`) |
| Required CI/pre-commit unit tests & LuaLS type-checking | `scripts/test.ps1` & `scripts/lint.ps1` |
