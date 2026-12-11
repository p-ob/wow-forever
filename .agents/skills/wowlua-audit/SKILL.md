---
name: wowlua-audit
description: >-
  Run optional, advisory wowlua static analysis against plain-Lua WoW: Forever
  (camelot) addons to catch subtle Lua footguns, wrong WoW struct fields,
  removed Classic globals, and unguarded 12.0 secret values. Use when the user
  asks for a wowlua audit, deep static check, or pre-release code quality pass
  on one or more addons.
---

# wowlua Plain-Lua Audit (`camelot`)

This skill runs `wowlua check` as an **optional, advisory** static analyzer alongside `scripts/lint.ps1` (LuaLS) and `scripts/test.ps1` (Lua 5.1 compile + unit tests).

## Guardrails

- **Plain Lua only:** Keep all addon source files as plain `.lua`. Do **not** rename files to `.wowlua`, introduce `.wowlua` syntax, or add `--!strict` pragmas.
- **No committed manifests:** Do **not** commit `wowlua.json` or `wowlua.lock` into `addons/<AddonName>/`. Always use `scripts/wowlua-check.ps1`, which synthesizes a temporary manifest in `%TEMP%` and cleans it up automatically.
- **Advisory, not a replacement:** `scripts/test.ps1` and `scripts/lint.ps1` remain the required CI/pre-commit gates. Never weaken LuaLS `---@` annotations to silence `wowlua` warnings.

## Running the Audit

From the repository root:

```powershell
# Audit a single addon (recommended)
.\scripts\wowlua-check.ps1 -Addon Squawker

# Audit all addons
.\scripts\wowlua-check.ps1

# Include W2001 plain-Lua inference warnings (hidden by default)
.\scripts\wowlua-check.ps1 -Addon Squawker -All

# Machine-readable JSON output
.\scripts\wowlua-check.ps1 -Addon Squawker -Json
```

If `wowlua` is not installed on the machine, the script prints install instructions and exits `1`. Inform the user that `wowlua` is optional and not installed, and fall back to `scripts/lint.ps1` and `scripts/test.ps1`.

## Triaging Diagnostics

| Code | Priority | What It Means |
|---|---|---|
| `W2061` | **High (real bug)** | Lua `a and nil or b` ternary bug—always evaluates to `b` because `nil` is falsy. Replace with `if`/`else` or `not a and b or nil`. |
| `W2003` | **High (real bug)** | Accessing a field/method that does not exist on a `camelot` WoW API struct (e.g., `WhoInfo.guild` instead of `WhoInfo.fullGuildName`). Verify against `scripts/query-api.ps1` before fixing. |
| `W1001` | **High** | Undeclared or removed Classic global on `camelot` (e.g., `GetSpellInfo`). Verify with `.\scripts\query-api.ps1 -Global <Name>`. |
| `W1003` / `W1004` / `W1005` | **Medium** | Unused locals, shadowed outer locals, or unreachable code. Clean up when safe. |
| `W2040` | **Inspect carefully** | Potentially unguarded 12.0/Midnight secret value. **Real bugs** include comparing/indexing a value *before* checking `Util.HasSecret(...)` or omitting a secret guard entirely. **Expected false positives:** `wowlua` only narrows on direct `issecretvalue(v)` / `canaccessvalue(v)` calls, so calls guarded via `Util.HasSecret(v)` or `hasanysecretvalues(v)` will still emit `W2040`. |
| `W2001` | **Low (usually noise)** | Plain-Lua assignment inference (e.g., `Frame is not assignable to nil` on `local ui = { mainFrame = nil }` tables), because `wowlua` does not read LuaLS `---@type` comments. Omitted by default; pass `-All` to inspect. |

## Verification After Fixes

If you fix any real bugs surfaced by the audit:

1. Run `.\scripts\test.ps1` and `.\scripts\lint.ps1` and confirm both pass cleanly.
2. Re-run `.\scripts\wowlua-check.ps1 -Addon <AddonName>` to confirm the targeted diagnostics are resolved.
3. Verify `git status` shows no stray `wowlua.json` or `wowlua.lock` files.
