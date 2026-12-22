#!/usr/bin/env bash
set -euo pipefail

# Trust the bind-mounted workspace directory (UID may differ on Windows/macOS hosts)
git config --global --add safe.directory "$(pwd)"

# Enable repository pre-commit hook (runs scripts/test.ps1 + scripts/lint.ps1)
git config core.hooksPath .githooks

# Bootstrap gitignored WoW: Forever API snapshot & LuaLS types if missing
if [ ! -f docs/api.json ] || [ ! -f types/WowForeverAPI.lua ]; then
    echo "Bootstrapping docs/api.json and types/WowForeverAPI.lua..."
    if ! pwsh -NoProfile -File ./scripts/query-api.ps1 -Update; then
        echo "Warning: could not download WoW: Forever API snapshot (offline?). Run 'pwsh ./scripts/query-api.ps1 -Update' later." >&2
    fi
fi
