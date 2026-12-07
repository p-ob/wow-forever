<#
.SYNOPSIS
    Detects version-bumped WoW: Forever addons, packages them, and publishes GitHub Releases (with git tags).
.DESCRIPTION
    Designed for both GitHub Actions (auto-release on .toc version bump on main, or manual workflow_dispatch)
    and local dry-runs.

    For each addon queued for release:
      1. Reads `## Version:` from `addons/<AddonName>/src/<AddonName>.toc`.
      2. When auto-detecting changed addons (no `-AddonName`), skips any addon with `## X-AutoRelease: false` in its `.toc`.
      3. Checks whether tag `<AddonName>-v<Version>` already exists.
      4. Packages `dist/<AddonName>-<Version>.zip` via `scripts/package.ps1`.
      5. Generates release notes from the matching `## [<Version>]` section in `addons/<AddonName>/CHANGELOG.md`
         (falling back to commits touching `addons/<AddonName>/` since the previous `<AddonName>-v*` tag).
      6. Runs `gh release create <AddonName>-v<Version>` (which atomically creates the git tag and GitHub Release).
.EXAMPLE
    # Preview what would be released for Squawker without publishing
    .\scripts\release.ps1 -AddonName Squawker -DryRun

    # Preview what changed between HEAD~1 and HEAD
    .\scripts\release.ps1 -BaseRef HEAD~1 -HeadRef HEAD -DryRun
#>
[CmdletBinding()]
param(
    [string]$AddonName,

    [string]$BaseRef,

    [string]$HeadRef = "HEAD",

    [string]$Repo,

    [switch]$CheckOnly,

    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$addonsRoot = Join-Path $repoRoot "addons"
$packageScript = Join-Path $PSScriptRoot "package.ps1"

function Get-RepoSlug([string]$explicitRepo) {
    if ($explicitRepo) { return $explicitRepo }
    if ($env:GITHUB_REPOSITORY) { return $env:GITHUB_REPOSITORY }
    $remote = (& git -C $repoRoot remote get-url origin 2>$null)
    if ($LASTEXITCODE -eq 0 -and $remote) {
        if ($remote -match 'github\.com[:/]([^/]+/[^/.]+?)(?:\.git)?$') {
            return $Matches[1]
        }
    }
    return $null
}

function Get-AddonVersion([string]$name) {
    $tocPath = Join-Path (Join-Path (Join-Path $addonsRoot $name) "src") "$name.toc"
    if (-not (Test-Path -LiteralPath $tocPath)) {
        throw "TOC file not found: $tocPath"
    }
    $verLine = Get-Content -LiteralPath $tocPath | Where-Object { $_ -match '^##\s*Version:\s*(.+)$' } | Select-Object -First 1
    if (-not $verLine -or $verLine -notmatch '^##\s*Version:\s*(.+)$') {
        throw "No '## Version:' field found in $tocPath"
    }
    $ver = $Matches[1].Trim()
    if (-not $ver -or $ver -match '\s') {
        throw "Invalid '## Version:' value '$ver' in $tocPath"
    }
    return $ver
}

function Test-AutoReleaseEnabled([string]$name) {
    $tocPath = Join-Path (Join-Path (Join-Path $addonsRoot $name) "src") "$name.toc"
    if (-not (Test-Path -LiteralPath $tocPath)) {
        return $true
    }
    $line = Get-Content -LiteralPath $tocPath | Where-Object { $_ -match '^##\s*X-AutoRelease:\s*(.+)$' } | Select-Object -First 1
    if ($line -and $line -match '^##\s*X-AutoRelease:\s*(.+)$') {
        $val = $Matches[1].Trim()
        if ($val -match '^(false|0|no)$') {
            return $false
        }
    }
    return $true
}

function Test-TagExists([string]$tag) {
    $existing = @(& git -C $repoRoot tag --list $tag)
    return ($existing.Count -gt 0 -and [string]::IsNullOrWhiteSpace($existing[0]) -eq $false)
}

function Get-ChangedAddons([string]$base, [string]$head) {
    $allZero = "0000000000000000000000000000000000000000"
    $files = @()

    if ($base -and $base -ne $allZero) {
        $files = @(& git -C $repoRoot diff --name-only "$base..$head")
    } else {
        $parent = & git -C $repoRoot rev-parse -q --verify "$head~1" 2>$null
        if ($LASTEXITCODE -eq 0 -and $parent) {
            $files = @(& git -C $repoRoot diff --name-only "$parent..$head")
        } else {
            $files = @(& git -C $repoRoot diff-tree --no-commit-id --name-only -r --root $head)
        }
    }

    $addons = [System.Collections.Generic.List[string]]::new()
    foreach ($f in $files) {
        if ($f -match '^addons/([^/]+)/src/([^/]+)\.toc$' -and $Matches[1] -eq $Matches[2]) {
            $name = $Matches[1]
            $tocPath = Join-Path (Join-Path (Join-Path $addonsRoot $name) "src") "$name.toc"
            if ((Test-Path -LiteralPath $tocPath) -and -not $addons.Contains($name)) {
                $addons.Add($name)
            }
        }
    }
    return @($addons | Sort-Object)
}

function Get-ChangelogNotes([string]$addon, [string]$version) {
    $changelogPath = Join-Path (Join-Path $addonsRoot $addon) "CHANGELOG.md"
    if (-not (Test-Path -LiteralPath $changelogPath -PathType Leaf)) {
        return $null
    }

    $escapedVer = [regex]::Escape($version)
    $headingPattern = "^##\s+(?:\[v?$escapedVer\]|v?$escapedVer)(?:\s|$)"
    $lines = @(Get-Content -LiteralPath $changelogPath)

    $inSection = $false
    $section = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $lines) {
        if (-not $inSection) {
            if ($line -match $headingPattern) {
                $inSection = $true
            }
            continue
        }

        if ($line -match '^#{1,2}\s+' -or $line -match '^\[[^\]]+\]:\s+\S+') {
            break
        }
        $section.Add($line)
    }

    if (-not $inSection) {
        return $null
    }

    # Trim leading and trailing blank lines
    $start = 0
    while ($start -lt $section.Count -and [string]::IsNullOrWhiteSpace($section[$start])) {
        $start++
    }
    $end = $section.Count - 1
    while ($end -ge $start -and [string]::IsNullOrWhiteSpace($section[$end])) {
        $end--
    }
    if ($start -gt $end) {
        return $null
    }

    $trimmed = [System.Collections.Generic.List[string]]::new()
    for ($i = $start; $i -le $end; $i++) {
        $trimmed.Add($section[$i])
    }
    return ($trimmed -join "`n")
}

function Build-ReleaseNotes([string]$addon, [string]$version, [string]$tag, [string]$head, [string]$repoSlug) {
    $prevTag = @(& git -C $repoRoot tag --list "$addon-v*" --sort=-version:refname | Where-Object { $_ -and $_ -ne $tag }) | Select-Object -First 1

    $changelogNotes = Get-ChangelogNotes -addon $addon -version $version

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("## Changes")
    $lines.Add("")

    if ($changelogNotes) {
        $lines.Add($changelogNotes)
    } else {
        Write-Warning "No CHANGELOG.md section found for $addon v$version; falling back to git commit log."

        $logArgs = @("-C", $repoRoot, "log", "--no-merges", "--pretty=format:- %s (%h)")
        if ($prevTag) {
            $logArgs += "$prevTag..$head"
        } else {
            $logArgs += $head
        }
        $logArgs += "--"
        $logArgs += "addons/$addon"

        $commits = @(& git @logArgs | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($commits.Count -gt 0) {
            foreach ($c in $commits) {
                $lines.Add($c)
            }
        } else {
            $lines.Add("- Release $addon v$version")
        }
    }

    $lines.Add("")
    $lines.Add("## Installation")
    $lines.Add("")
    $lines.Add("1. Download ``$addon-$version.zip`` below.")
    $lines.Add("2. Extract the ``$addon/`` folder into ``World of Warcraft\_forever_\Interface\AddOns\``.")
    $lines.Add("3. Restart WoW: Forever or run ``/reload``.")

    if ($prevTag -and $repoSlug) {
        $lines.Add("")
        $lines.Add("**Full Changelog**: https://github.com/$repoSlug/compare/$prevTag...$tag")
    }

    return ($lines -join "`n")
}

# 1. Determine candidate addons
$candidateAddons = @()
if ($AddonName) {
    $candidateAddons = @($AddonName)
} else {
    $candidateAddons = @(Get-ChangedAddons $BaseRef $HeadRef)
}

# 2. Filter to addons eligible for release whose <Addon>-v<Version> tag does not yet exist
$toRelease = [System.Collections.Generic.List[PSCustomObject]]::new()
foreach ($name in $candidateAddons) {
    $ver = Get-AddonVersion $name
    if (-not $AddonName -and -not (Test-AutoReleaseEnabled $name)) {
        Write-Host "Skipping $name ($ver): X-AutoRelease is disabled in $name.toc." -ForegroundColor Yellow
        continue
    }
    $tag = "$name-v$ver"
    if (Test-TagExists $tag) {
        Write-Host "Skipping $name ($ver): tag '$tag' already exists." -ForegroundColor Yellow
        continue
    }
    $toRelease.Add([PSCustomObject]@{
        Addon   = $name
        Version = $ver
        Tag     = $tag
    })
}

if ($CheckOnly) {
    $hasReleases = if ($toRelease.Count -gt 0) { "true" } else { "false" }
    $summary = ($toRelease | ForEach-Object { $_.Tag }) -join ", "
    Write-Host "Release check: has_releases=$hasReleases$(if ($summary) { " ($summary)" })"
    if ($env:GITHUB_OUTPUT) {
        "has_releases=$hasReleases" | Out-File -FilePath $env:GITHUB_OUTPUT -Encoding utf8 -Append
    }
    exit 0
}

if ($toRelease.Count -eq 0) {
    Write-Host "No new addon versions to release."
    exit 0
}

$targetSha = (& git -C $repoRoot rev-parse $HeadRef).Trim()
$repoSlug = Get-RepoSlug $Repo

# 3. Package & publish each release
foreach ($item in $toRelease) {
    $addon = $item.Addon
    $ver = $item.Version
    $tag = $item.Tag

    Write-Host "`n=== Releasing $addon v$ver ($tag) ===" -ForegroundColor Cyan

    & $packageScript -AddonName $addon
    $zipPath = Join-Path (Join-Path $repoRoot "dist") "$addon-$ver.zip"
    if (-not (Test-Path -LiteralPath $zipPath)) {
        throw "Expected packaged zip not found: $zipPath"
    }

    $notes = Build-ReleaseNotes -addon $addon -version $ver -tag $tag -head $targetSha -repoSlug $repoSlug
    $notesFile = Join-Path ([System.IO.Path]::GetTempPath()) "release-notes-$tag.md"
    Set-Content -LiteralPath $notesFile -Value $notes -Encoding utf8

    $ghArgs = @(
        "release", "create", $tag, $zipPath,
        "--target", $targetSha,
        "--title", "$addon v$ver",
        "--notes-file", $notesFile
    )
    if ($ver -match '-') {
        $ghArgs += "--prerelease"
    }

    if ($DryRun) {
        Write-Host "[DryRun] Would run: gh $($ghArgs -join ' ')" -ForegroundColor Yellow
        Write-Host "--- Generated Release Notes ---" -ForegroundColor DarkGray
        Write-Host $notes
        Write-Host "-------------------------------" -ForegroundColor DarkGray
    } else {
        & gh @ghArgs
        if ($LASTEXITCODE -ne 0) {
            throw "gh release create failed for $tag (exit code $LASTEXITCODE)"
        }
        Write-Host "Published GitHub Release $tag" -ForegroundColor Green
    }

    Remove-Item -LiteralPath $notesFile -Force -ErrorAction SilentlyContinue
}
