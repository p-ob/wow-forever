---
name: wowlua-screenshot
description: >-
  Render headless UI screenshots of WoW: Forever (camelot) addons as PNGs using
  `wowlua screenshot` via `scripts/wowlua-screenshot.ps1`. Use whenever the user
  asks for UI screenshots, visual previews, PR images, or visual verification of
  addon frames without launching the live WoW client.
---

# wowlua Headless UI Screenshots (`camelot`)

`wowlua` (bundled locally under `tools/wowlua/`) includes an emulated WoW UI renderer (`wowlua screenshot`) that renders real addon frames — including WoW icons, textures, `SetRotation`, and Friz Quadrata fonts — directly to PNG files without needing a running WoW client.

## Guardrails

- **Never commit `wowlua.json`, `wowlua.lock`, or `.test.wowlua` files into `addons/<AddonName>/`.** Always use `scripts/wowlua-screenshot.ps1`, which synthesizes a temporary package in `%TEMP%` and cleans it up automatically.
- **Keep temporary scene scripts in scratch** (`<appDataDir>\brain\<conversation-id>\scratch\`) and write output PNGs into the artifacts directory (`<appDataDir>\brain\<conversation-id>\`) so you can inspect them with `read_file` and embed them in artifacts or share them with the user.
- **Plain Lua only in `addons/`:** Only the temporary scene driver script uses `.test.wowlua` syntax (`import test from "wowlua:test"` and `@test("...")`).

## Writing a Scene Script (`scene.test.wowlua`)

Each `@test("name")` function sets up SavedVariables, mocks any needed world state (`C_Map`, `GetPlayerFacing`, etc.), fires `ADDON_LOADED` / events or ticks `OnUpdate`, and leaves the target frame shown at the end of the test:

```lua
import test from "wowlua:test"

@test("my_scene")
local function my_scene()
    -- 1. Seed SavedVariables before firing ADDON_LOADED
    _G["HarvesterDB"] = { ... }
    _G["HarvesterCharDB"] = { version = 1, filterMode = "all" }

    -- 2. Override world state (cast to `any` in .wowlua to bypass strict mock types)
    local cmap: any = C_Map
    cmap.GetBestMapForUnit = function() return 1429 end
    cmap.GetMapWorldSize = function() return 2000, 1500 end
    cmap.GetPlayerMapPosition = function()
        return { GetXY = function() return 0.50, 0.50 end }
    end
    local g: any = _G
    g.GetPlayerFacing = function() return 0 end

    -- 3. Initialize addon & trigger the UI state you want to capture
    local ef: any = _G["HarvesterEventFrame"]
    if ef and ef:GetScript("OnEvent") then
        ef:GetScript("OnEvent")(ef, "ADDON_LOADED", "Harvester")
    end
    local ticker: any = _G["HarvesterProximityAlertTicker"]
    if ticker and ticker:GetScript("OnUpdate") then
        ticker:GetScript("OnUpdate")(ticker, 0.6)
    end
end
```

## Capturing a Screenshot

From the repository root:

```powershell
.\scripts\wowlua-screenshot.ps1 `
    -Addon Harvester `
    -Script "C:\path\to\scene.test.wowlua" `
    -Test my_scene `
    -Frame HarvesterVisionCallout `
    -Scale 2 `
    -Output "C:\path\to\output.png"
```

### Useful Options

- `-Frame <GlobalFrameName>`: Crops cleanly to a single named frame (e.g., `HarvesterVisionCallout`, `HarvesterMainFrame`, `HarvesterWaypointHUD`). Omit to capture the full screen.
- `-Test <Name>`: Selects one `@test("...")` function when a scene file defines multiple states.
- `-Scale <N>`: Render scale multiplier (default `2` for crisp retina-quality PNGs).
- `-World`: Renders the 3D WoW world behind the UI (requires a local WoW installation and may need `BypassSandbox: true` to read WoW's install directory).

## Inspecting & Sharing Results

1. Always inspect the generated PNG with `read_file` to verify alignment, text truncation, colors, and icon/arrow rendering before sharing.
2. Remember that `scripts/wowlua-screenshot.ps1` automatically injects standard Blizzard font objects (`GameFontNormal`, `GameFontHighlightSmall`, etc.) via a temporary shim so headless `camelot` renders cleanly even without FrameXML.
