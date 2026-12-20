# WoW: Forever Interactive Sandbox

A local, zero-build browser sandbox and **Admin Console** for testing WoW: Forever (`camelot`) addons at **60 FPS** without launching the World of Warcraft client. Powered by [`@wowlua/web`](https://wowlua.dev).

## Quick Start

From the repository root:

```powershell
.\scripts\wowlua-sandbox.ps1 -Addon Azerotchi
```

On first run, the script installs `@wowlua/web` into `sandbox/node_modules/` (gitignored), starts the local Node server on `http://127.0.0.1:4173`, and opens the sandbox in your browser.

## What It Does

- **Direct-from-disk loading:** Serves `addons/<Name>/src/` (including `.tga` textures and embedded `libs/` referenced by the `.toc`) directly into an in-memory `wowlua` package with **Auto-Reload on file save**—never writes `wowlua.json` into `addons/`.
- **60 FPS Canvas & 2-Player Split Mode:** Renders frames on WebGPU/WebGL2 with real mouse hover, click, and keyboard input. Toggle **2-Player Split** in the top bar to run **Player A (`Hero-Camelot`)** and **Player B (`Elara-Camelot`)** side-by-side with automatic party linking and live bidirectional `C_ChatInfo.SendAddonMessage` ↔ `CHAT_MSG_ADDON` bridging.
- **Admin Console:**
  - **Time & World:** Pause/resume, frame-step, speed (`0.25x`–`4x`), instant time skips (`+5m` to `+24h`), combat/boss-kill/level-up/death/resting/weather triggers, and a custom `fireEvent` launcher.
  - **Social / Peer:** Simulate another player sending whispers, party/guild/say/emote messages, `CHAT_MSG_ADDON` payloads, party/guild roster changes, loot rolls, plus an **Outbound Addon Message Inspector** with one-click **Echo as Peer**.
  - **Lua / Mock REPL:** Run arbitrary Lua + `mock.*` scripts against the live running addon.
- **Optional WoW Assets:** Click **Load Blizzard UI** to fetch Camelot FrameXML (cached by your browser) or **Link WoW Folder** (Chrome/Edge) to read real WoW textures and fonts directly from disk.

## Architecture

- `server.mjs` — Lightweight Node HTTP server with COOP/COEP headers, `/api/addons`, `/api/addon/:name` (TOC parser + binary asset bundler), and `/api/addon/:name/watch` (SSE file watcher).
- `public/sandbox-worker.js` — Custom Web Worker wrapping `@wowlua/web` with binary `.tga` loading (`writeHostFile`) and controllable virtual clock (`setPaused`, `setSpeed`, `stepFrame`).
- `public/sandbox-client.js` — Reusable `SandboxClient` wrapper designed so Phase 2 (side-by-side 2-player mode) can instantiate two workers and bridge addon messages/chat between them.
- `public/app.js`, `public/index.html`, `public/styles.css` — Viewport, WoW color-coded chat/output feed, and Admin Console UI.
