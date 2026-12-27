---
name: gh-pr-threads
description: >-
  List, reply to, resolve, and unresolve GitHub Pull Request review threads
  using `scripts/pr-threads.ps1` colocated in this skill. Use whenever
  reviewing PR feedback, replying to inline review comments, or
  resolving/reopening PR review conversations.
---

# Managing GitHub PR Review Threads (`pr-threads.ps1`)

`gh` does not have a built-in command to list unresolved review threads or resolve them. Use `.agents\skills\gh-pr-threads\scripts\pr-threads.ps1`, which wraps `gh api graphql` using your existing `gh` authentication (no token extraction, no PowerShell 5.1 multiline GraphQL quoting issues, and works in both Windows PowerShell 5.1 and Linux `pwsh` from any GitHub repository).

## Common Commands

### 1. List Unresolved Review Threads

```powershell
# Auto-detects the PR for the current branch and repo from git origin
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1

# Target a specific PR (or include already-resolved threads with -All)
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42 -All

# Structured JSON output for scripting/inspection
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42 -Json
```

Each thread prints its stable GraphQL node ID (`PRRT_...`), file and line, comment count, author/snippet, and URL.

### 2. Reply to a Thread and Resolve It

```powershell
# Reply and resolve in one step
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Reply PRRT_kwDOExample123 -Body "Fixed in abc1234 — guarded nil return." -AndResolve

# Multi-line reply from a file
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Reply PRRT_kwDOExample123 -BodyFile "C:\path\to\reply.md" -AndResolve
```

Note: `-Pr` is not required for `-Reply`, `-Resolve`, or `-Unresolve` because `PRRT_...` node IDs are globally unique.

### 3. Resolve or Unresolve Specific Threads

```powershell
# Resolve one or more threads
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Resolve PRRT_kwDOExample123, PRRT_kwDOExample456

# Reopen (unresolve) a thread
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Unresolve PRRT_kwDOExample123
```

### 4. Resolve All Unresolved Threads

Preview with `-DryRun` first when batch-resolving:

```powershell
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42 -ResolveAll -DryRun
.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr 42 -ResolveAll
```

## Recommended Workflow for Addressing PR Feedback

1. Run `.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr <N>` to inspect every unresolved thread.
2. Make the code changes, run `.\scripts\test.ps1` and `.\scripts\lint.ps1`, and push the commit(s).
3. For each addressed thread, reply with a brief note (e.g., what changed / commit hash) and resolve it using `-Reply <PRRT_...> -Body "..." -AndResolve`.
4. Leave any thread that still needs human discussion unresolved (reply without `-AndResolve`).
5. Re-run `.\.agents\skills\gh-pr-threads\scripts\pr-threads.ps1 -Pr <N>` to confirm no intended threads were missed.
