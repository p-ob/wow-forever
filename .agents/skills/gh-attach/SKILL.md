---
name: gh-attach
description: >-
  Attach local screenshots, GIFs, and videos to GitHub issues, pull request
  descriptions, PR comments, and reviews using `gh`'s native `--attach` flag.
  Use whenever attaching visual previews, before/after screenshots, or
  animations to a GitHub issue or PR.
---

# Attaching Media to GitHub Issues & PRs (`gh --attach`)

GitHub CLI (`gh` v2.99.0+, installed locally and in `.devcontainer/`) natively uploads local images and videos and rewrites or appends Markdown links automatically via `--attach`. Do **not** extract tokens with `gh auth token` or hit undocumented upload endpoints manually.

## Supported Commands & Formats

- **Commands:** `gh pr create`, `gh pr edit`, `gh pr comment`, `gh pr review`, `gh issue create`, `gh issue edit`, `gh issue comment`
- **Formats:** PNG, JPEG, GIF, WebP, SVG, MP4, MOV, WebM (up to 50 files per command; requires push/write access to the repo)

## Usage Patterns

### 1. Inline Placement (Recommended for PR/Issue Descriptions)

Reference the local file path directly in your Markdown body, then pass the same path to `--attach`. `gh` uploads the file and rewrites the local path in-place to the hosted GitHub asset URL:

```powershell
# Put multi-line Markdown in a temp/scratch file to avoid PowerShell quoting issues
gh pr edit 42 --body-file "C:\path\to\pr-body.md" `
    --attach "C:\path\to\before.png" `
    --attach "C:\path\to\after.png"
```

Inside `pr-body.md`:
```markdown
| Before | After |
| --- | --- |
| ![Before](C:\path\to\before.png) | ![After](C:\path\to\after.png) |
```

### 2. Appended Attachments with Custom Alt Text

Any `--attach` file not referenced in the body is automatically appended to the end of the body. Append `#<alt text>` after the file path to set the Markdown alt text (otherwise the filename is used):

```powershell
gh pr comment 42 `
    --body "Updated HUD layout after feedback:" `
    --attach ".\after.png#Updated HUD layout"
```

### 3. Pairing with `wowlua-screenshot`

1. Render the addon screenshot PNG via `scripts/wowlua-screenshot.ps1` into the artifacts directory.
2. Visually inspect the PNG with `read_file` to verify alignment, text, and colors.
3. Attach the verified PNG directly to the PR or issue using `gh ... --attach`.

## Tips & Guardrails

- Prefer `--body-file` over inline `--body` for multi-line Markdown in Windows PowerShell 5.1.
- Never commit temporary PR screenshots into the repository just to link them via `raw.githubusercontent.com`—use `--attach` instead.
- If running inside a restricted sandbox where `gh` cannot reach GitHub or read its config, run the `gh` command outside the sandbox (`BypassSandbox: true`) rather than improvising workarounds.
