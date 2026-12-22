<#
.SYNOPSIS
    Runs optional, advisory wowlua static analysis (`wowlua check`) against plain-Lua WoW: Forever addons.
.DESCRIPTION
    Synthesizes a temporary wowlua.json in %TEMP% targeting the `camelot` (WoW: Forever) flavor with
    `check.lua = true`, copying each addon's `src/` folder into %TEMP% so the repo working tree stays
    completely untouched (no wowlua.json or wowlua.lock files created in addons/).

    This tool is purely advisory and complements `scripts/lint.ps1` (LuaLS) and `scripts/test.ps1`
    (Lua 5.1 compile + unit tests). It is especially effective at catching:
      - W2061: Lua `a and nil or b` ternary bugs
      - W2003: Wrong/missing WoW API struct fields (e.g. WhoInfo.guild)
      - W2040: Potentially unguarded Midnight/12.0 secret values
      - W1001: Removed Classic globals / undeclared globals on `camelot`
      - W1003 / W1004 / W1005: Unused locals, shadowing, unreachable code

    By default, plain-Lua `W2001` assignment-inference noise (caused by `= nil` table fields because
    wowlua ignores LuaLS `---@type` comments) is summarized rather than printed line-by-line.
    Pass `-All` to display every diagnostic including `W2001`.
.PARAMETER Addon
    Limit analysis to a single addon folder name under addons/ (e.g. -Addon Squawker).
.PARAMETER WowluaPath
    Explicit path to the `wowlua` binary. Defaults to $env:WOWLUA_PATH, PATH, tools/wowlua/, or
    standard user install locations.
.PARAMETER All
    Include `W2001` plain-Lua inference warnings in detailed output.
.PARAMETER Json
    Emit raw diagnostic objects as JSON.
.EXAMPLE
    .\scripts\wowlua-check.ps1 -Addon Squawker
    .\scripts\wowlua-check.ps1 -Addon Commander -All
    .\scripts\wowlua-check.ps1
#>
[CmdletBinding()]
param(
    [string]$Addon,
    [string]$WowluaPath = $env:WOWLUA_PATH,
    [switch]$All,
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$repoRoot = Split-Path -Parent $PSScriptRoot
$addonsRoot = Join-Path $repoRoot "addons"

function Resolve-Wowlua([string]$explicit) {
    if ($explicit -and (Test-Path -LiteralPath $explicit -PathType Leaf)) {
        return (Resolve-Path -LiteralPath $explicit).Path
    }
    $cmd = Get-Command "wowlua" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) {
        return $cmd.Source
    }
    $exeName = if ([System.IO.Path]::DirectorySeparatorChar -eq '/') { "wowlua" } else { "wowlua.exe" }
    # Check repo-local tools/wowlua/ (and also parent repo tools/ when invoked from a git worktree inside tools/)
    $searchRoots = [System.Collections.Generic.List[string]]::new()
    $searchRoots.Add((Join-Path $repoRoot "tools/wowlua"))
    $parentTools = Join-Path (Split-Path -Parent $repoRoot) "wowlua"
    if (Test-Path -LiteralPath $parentTools) {
        $searchRoots.Add($parentTools)
    }
    foreach ($root in $searchRoots) {
        if (Test-Path -LiteralPath $root) {
            $found = Get-ChildItem -LiteralPath $root -Recurse -Filter $exeName -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) {
                return $found.FullName
            }
        }
    }
    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $env:HOME }
    if ($homeDir) {
        $candidates = @(
            (Join-Path $homeDir ".wowlua/bin/$exeName"),
            (Join-Path $homeDir ".local/bin/$exeName")
        )
        if ($env:LOCALAPPDATA) {
            $candidates += (Join-Path $env:LOCALAPPDATA "Programs\wowlua\$exeName")
            $candidates += (Join-Path $env:LOCALAPPDATA "wowlua\bin\$exeName")
        }
        foreach ($c in $candidates) {
            if (Test-Path -LiteralPath $c -PathType Leaf) {
                return $c
            }
        }
    }
    return $null
}

$wowluaExe = Resolve-Wowlua $WowluaPath
if (-not $wowluaExe) {
    Write-Host "wowlua binary not found." -ForegroundColor Yellow
    Write-Host "Install wowlua (optional advisory tool) via:" -ForegroundColor DarkGray
    Write-Host "  Windows: irm https://github.com/DomenikIrrgang/wowlua/releases/latest/download/install.ps1 | iex" -ForegroundColor DarkGray
    Write-Host "  macOS/Linux: curl -fsSL https://github.com/DomenikIrrgang/wowlua/releases/latest/download/install.sh | sh" -ForegroundColor DarkGray
    Write-Host "Or pass -WowluaPath <path> / set `$env:WOWLUA_PATH, or place wowlua.exe under tools\wowlua\." -ForegroundColor DarkGray
    exit 1
}

$addonDirs = @(Get-ChildItem -LiteralPath $addonsRoot -Directory | Sort-Object Name)
if ($Addon) {
    $addonDirs = @($addonDirs | Where-Object { $_.Name -ieq $Addon })
    if ($addonDirs.Count -eq 0) {
        Write-Host "FAIL: Addon '$Addon' not found under $addonsRoot" -ForegroundColor Red
        exit 1
    }
}

$allJsonResults = [System.Collections.Generic.List[object]]::new()
$runFailures = 0

foreach ($addonDirObj in $addonDirs) {
    $addonName = $addonDirObj.Name
    $srcDir = Join-Path $addonDirObj.FullName "src"
    if (-not (Test-Path -LiteralPath $srcDir)) {
        continue
    }

    $tocFile = Get-ChildItem -LiteralPath $srcDir -Filter "$addonName.toc" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $tocFile) {
        $tocFile = Get-ChildItem -LiteralPath $srcDir -Filter "*.toc" -File -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1
    }
    if (-not $tocFile) {
        continue
    }

    $title = $addonName
    $version = "0.1.0"
    $author = "P-OB"
    $savedVars = [System.Collections.Generic.List[string]]::new()
    $savedVarsPerChar = [System.Collections.Generic.List[string]]::new()
    $loadOrder = [System.Collections.Generic.List[string]]::new()

    foreach ($rawLine in (Get-Content -LiteralPath $tocFile.FullName)) {
        $line = $rawLine.Trim()
        if (-not $line) { continue }
        if ($line.StartsWith("##")) {
            if ($line -match '^##\s*Title\s*:\s*(.+)$') {
                $title = $Matches[1].Trim()
            } elseif ($line -match '^##\s*Version\s*:\s*(\d+\.\d+\.\d+)') {
                $version = $Matches[1].Trim()
            } elseif ($line -match '^##\s*Author\s*:\s*(.+)$') {
                $author = $Matches[1].Trim()
            } elseif ($line -match '^##\s*SavedVariables\s*:\s*(.+)$') {
                foreach ($sv in ($Matches[1] -split ',')) {
                    $svTrim = $sv.Trim()
                    if ($svTrim) { $savedVars.Add($svTrim) }
                }
            } elseif ($line -match '^##\s*SavedVariablesPerCharacter\s*:\s*(.+)$') {
                foreach ($sv in ($Matches[1] -split ',')) {
                    $svTrim = $sv.Trim()
                    if ($svTrim) { $savedVarsPerChar.Add($svTrim) }
                }
            }
            continue
        }
        if ($line.StartsWith("#")) { continue }
        $rel = "src/" + $line.Replace('\', '/')
        $loadOrder.Add($rel)
    }

    if ($loadOrder.Count -eq 0) {
        continue
    }

    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("wow-wowlua-" + $addonName.ToLowerInvariant() + "-" + [System.Guid]::NewGuid().ToString("N"))
    $linkPath = Join-Path $tempDir "src"
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

    try {
        # Copy src/ excluding gitignored Libs/ junctions (which appear as dangling symlinks inside Linux containers)
        New-Item -ItemType Directory -Path $linkPath -Force | Out-Null
        foreach ($child in @(Get-ChildItem -LiteralPath $srcDir | Where-Object { $_.Name -ine "Libs" })) {
            Copy-Item -LiteralPath $child.FullName -Destination (Join-Path $linkPath $child.Name) -Recurse -Force
        }

        # Populate any Libs/<LibName>/ referenced by the TOC directly from repo libs/
        $repoLibs = Join-Path $repoRoot "libs"
        $copiedLibs = @{}
        foreach ($rel in $loadOrder) {
            if ($rel -match '^src/Libs/([^/]+)/') {
                $libName = $Matches[1]
                if ($copiedLibs.ContainsKey($libName)) { continue }
                $copiedLibs[$libName] = $true
                $dstLib = Join-Path (Join-Path $linkPath "Libs") $libName
                $srcLib = Join-Path $repoLibs $libName
                if (Test-Path -LiteralPath $srcLib) {
                    New-Item -ItemType Directory -Path (Split-Path -Parent $dstLib) -Force | Out-Null
                    Copy-Item -LiteralPath $srcLib -Destination $dstLib -Recurse -Force
                }
            }
        }
        $tempLibs = Join-Path $linkPath "Libs"
        if (Test-Path -LiteralPath $tempLibs) {
            Get-ChildItem -LiteralPath $tempLibs -Recurse -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -eq "tests" -or $_.Name -eq "Types.lua" } |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }

        $addonMeta = [ordered]@{
            title = $title
        }
        if ($savedVars.Count -gt 0) {
            $addonMeta["saved-variables"] = @($savedVars)
        }
        if ($savedVarsPerChar.Count -gt 0) {
            $addonMeta["saved-variables-per-character"] = @($savedVarsPerChar)
        }

        $manifest = [ordered]@{
            package = [ordered]@{
                name    = $addonName.ToLowerInvariant()
                version = $version
                authors = @($author)
                wowlua  = "^0.13"
            }
            addon   = $addonMeta
            flavors = [ordered]@{
                camelot = @{}
            }
            check   = [ordered]@{
                lua = $true
            }
            build   = [ordered]@{
                "load-order" = @($loadOrder)
            }
        }

        $manifestPath = Join-Path $tempDir "wowlua.json"
        $manifestJson = $manifest | ConvertTo-Json -Depth 6
        [System.IO.File]::WriteAllText($manifestPath, $manifestJson, [System.Text.UTF8Encoding]::new($false))

        $rawLines = @()
        $wowluaExit = 0
        $prevEap = $ErrorActionPreference
        Push-Location $tempDir
        try {
            $ErrorActionPreference = "Continue"
            $rawLines = @(& $wowluaExe check --flavor camelot --message-format json 2>&1)
            $wowluaExit = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }
        } finally {
            $ErrorActionPreference = $prevEap
            Pop-Location
        }

        $diags = [System.Collections.Generic.List[object]]::new()
        foreach ($l in $rawLines) {
            $str = "$l".Trim()
            if (-not $str.StartsWith("{")) { continue }
            try {
                $obj = $str | ConvertFrom-Json
                if ($obj.PSObject.Properties["code"] -and $obj.code) {
                    $fileRel = if ($obj.PSObject.Properties["file"] -and $obj.file) {
                        ("addons/$addonName/" + $obj.file.Replace('\', '/'))
                    } else {
                        "addons/$addonName"
                    }
                    $entry = [ordered]@{
                        addon    = $addonName
                        code     = $obj.code
                        severity = if ($obj.PSObject.Properties["severity"]) { $obj.severity } else { "warning" }
                        file     = $fileRel
                        line     = if ($obj.PSObject.Properties["line"]) { $obj.line } else { 0 }
                        column   = if ($obj.PSObject.Properties["column"]) { $obj.column } else { 0 }
                        message  = if ($obj.PSObject.Properties["message"]) { $obj.message } else { "" }
                    }
                    $diags.Add([PSCustomObject]$entry)
                    $allJsonResults.Add([PSCustomObject]$entry)
                }
            } catch {
                # Ignore non-JSON status lines
            }
        }

        if ($wowluaExit -ne 0 -and $diags.Count -eq 0) {
            $runFailures++
            $errLines = @($rawLines | ForEach-Object { "$_" } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($Json) {
                [Console]::Error.WriteLine("FAIL: wowlua check failed for $addonName (exit code $wowluaExit) without producing diagnostics.")
                foreach ($el in $errLines) {
                    [Console]::Error.WriteLine("  $el")
                }
            } else {
                Write-Host "`n=== wowlua check (camelot): $addonName ($($loadOrder.Count) files) ===" -ForegroundColor Cyan
                Write-Host "  FAIL: wowlua exited with code $wowluaExit without producing diagnostics" -ForegroundColor Red
                foreach ($el in $errLines) {
                    Write-Host "  $el" -ForegroundColor DarkYellow
                }
            }
            continue
        }

        if (-not $Json) {
            Write-Host "`n=== wowlua check (camelot): $addonName ($($loadOrder.Count) files) ===" -ForegroundColor Cyan
            if ($diags.Count -eq 0) {
                Write-Host "  Clean: 0 diagnostics" -ForegroundColor Green
                continue
            }

            $grouped = @($diags | Group-Object code | Sort-Object Count -Descending)
            $summaryParts = @($grouped | ForEach-Object { "$($_.Name)=$($_.Count)" })
            Write-Host ("  Summary: " + ($summaryParts -join ", ")) -ForegroundColor DarkGray

            $toShow = @(if ($All) {
                $diags
            } else {
                $diags | Where-Object { $_.code -ne "W2001" }
            })
            $hiddenCount = $diags.Count - $toShow.Count

            foreach ($d in $toShow) {
                $color = switch ($d.code) {
                    "W2061" { "Red" }
                    "W2003" { "Red" }
                    "W1001" { "Red" }
                    "W2040" { "Yellow" }
                    default {
                        if ($d.severity -eq "error") { "Red" } else { "DarkYellow" }
                    }
                }
                Write-Host ("  [{0}] {1}:{2} {3}" -f $d.code, $d.file, $d.line, $d.message) -ForegroundColor $color
            }

            if ($hiddenCount -gt 0) {
                Write-Host ("  ({0} W2001 plain-Lua type-inference warning(s) omitted; pass -All to show)" -f $hiddenCount) -ForegroundColor DarkGray
            }
        }
    } finally {
        if (Test-Path -LiteralPath $tempDir) {
            Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

if ($runFailures -gt 0) {
    exit 1
}

if ($Json) {
    ConvertTo-Json -InputObject @($allJsonResults) -Depth 4
}

exit 0
