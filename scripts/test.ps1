<#
.SYNOPSIS
    Runs static checks, Lua 5.1 compilation checks, and unit tests for WoW: Forever addons.
.DESCRIPTION
    Cross-platform (Windows PowerShell 5.1 and PowerShell 7 on Windows/Linux/macOS).
    Requires a Lua 5.1 interpreter on PATH as `lua5.1`, `lua51`, `luajit`, or a `lua` that reports 5.1.
.PARAMETER SkipStatic
    Skips PowerShell static checks and runs only Lua 5.1 compilation + unit tests.
#>
[CmdletBinding()]
param(
    [switch]$SkipStatic
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$repoRoot = Split-Path -Parent $PSScriptRoot
$addonsRoot = Join-Path $repoRoot "addons"

# Repo-relative path with forward slashes (works on every OS and in Lua's loadfile).
function Get-RelativePath([string]$fullPath) {
    return $fullPath.Substring($repoRoot.Length).TrimStart('\', '/').Replace('\', '/')
}

function Resolve-Lua51 {
    foreach ($candidate in @("lua5.1", "lua51", "luajit")) {
        $cmd = Get-Command $candidate -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) {
            return $cmd.Source
        }
    }
    $luaCmd = Get-Command "lua" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($luaCmd) {
        $ver = & $luaCmd.Source -v 2>&1
        if ("$ver" -match "Lua 5\.1") {
            return $luaCmd.Source
        }
    }
    # Default location used by scripts/install-lua.ps1 (works even if this shell predates the PATH update)
    if ($env:LOCALAPPDATA) {
        $installed = Join-Path $env:LOCALAPPDATA "Programs\Lua51\lua5.1.exe"
        if (Test-Path $installed) {
            return $installed
        }
    }
    return $null
}

$failures = 0

if (-not $SkipStatic) {
    Write-Host "`n=== Static Checks ===" -ForegroundColor Cyan

    # 1. Verify every .toc references only files that exist on disk
    $tocFiles = @(Get-ChildItem $addonsRoot -Recurse -Filter "*.toc" | Sort-Object FullName)
    foreach ($toc in $tocFiles) {
        $addonDir = $toc.DirectoryName
        $entries = @(Get-Content $toc.FullName | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith("#") })
        $tocFailures = 0
        foreach ($entry in $entries) {
            # TOC entries use backslashes; normalize so the check also works on case-sensitive Unix filesystems.
            $rel = $entry.Trim().Replace('\', '/')
            $target = Join-Path $addonDir $rel
            if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
                Write-Host "  FAIL: $($toc.Name) references missing file: $rel" -ForegroundColor Red
                $tocFailures++
            }
        }
        if ($tocFailures -eq 0) {
            Write-Host "  PASS: $($toc.Name) ($($entries.Count) files verified)" -ForegroundColor Green
        }
        $failures += $tocFailures
    }

    # 2. Scan addon source files for Lua 5.2+ constructs forbidden in WoW Lua 5.1
    $luaFiles = @(Get-ChildItem $addonsRoot -Recurse -Filter "*.lua" | Where-Object { (Get-RelativePath $_.FullName) -match '^addons/[^/]+/src/' })
    $scanFailures = 0
    foreach ($f in $luaFiles) {
        $lines = Get-Content $f.FullName
        $lineNo = 0
        foreach ($raw in $lines) {
            $lineNo++
            $code = $raw -replace '--.*$', ''
            $code = $code -replace '"([^"\\]|\\.)*"', '""'
            $code = $code -replace "'([^'\\]|\\.)*'", "''"
            if ($code -match '\btable\.unpack\b') {
                Write-Host "  FAIL: $(Get-RelativePath $f.FullName):$lineNo uses Lua 5.2+ table.unpack (use unpack)" -ForegroundColor Red
                $scanFailures++
            }
            if ($code -match '\bgoto\s+[A-Za-z_]') {
                Write-Host "  FAIL: $(Get-RelativePath $f.FullName):$lineNo uses Lua 5.2+ goto" -ForegroundColor Red
                $scanFailures++
            }
        }
    }
    if ($scanFailures -eq 0) {
        Write-Host "  PASS: Lua 5.1 compatibility scan ($($luaFiles.Count) files)" -ForegroundColor Green
    }
    $failures += $scanFailures
}

$luaExe = Resolve-Lua51
if (-not $luaExe) {
    Write-Host "`nFAIL: Lua 5.1 interpreter not found on PATH (looked for lua5.1, lua51, luajit, or lua -v reporting 5.1)." -ForegroundColor Red
    Write-Host "Install Lua 5.1 and make sure it is on PATH, then re-run. On Windows: .\scripts\install-lua.ps1 (see README.md > Running Tests)." -ForegroundColor Yellow
    exit 1
}

# Discover addon source files and test suites here (portable), then hand them to the Lua runner.
$runnerArgs = @()
foreach ($addon in @(Get-ChildItem $addonsRoot -Directory | Sort-Object Name)) {
    $srcDir = Join-Path $addon.FullName "src"
    if (Test-Path $srcDir) {
        foreach ($f in @(Get-ChildItem $srcDir -Recurse -Filter "*.lua" | Sort-Object FullName)) {
            $runnerArgs += "compile=$(Get-RelativePath $f.FullName)"
        }
    }
    $testsDir = Join-Path $addon.FullName "tests"
    if (Test-Path $testsDir) {
        foreach ($f in @(Get-ChildItem $testsDir -Recurse -Filter "*.tests.lua" | Sort-Object FullName)) {
            $runnerArgs += "test=$(Get-RelativePath $f.FullName)"
        }
    }
}

Write-Host "`n=== Lua 5.1 Compile + Unit Tests ($luaExe) ===" -ForegroundColor Cyan
$runner = "scripts/lib/run_tests.lua"
Push-Location $repoRoot
try {
    & $luaExe $runner @runnerArgs
    if ($LASTEXITCODE -ne 0) {
        $failures++
    }
} finally {
    Pop-Location
}

if ($failures -gt 0) {
    Write-Host "`nTEST SUITE FAILED" -ForegroundColor Red
    exit 1
}

Write-Host "`nALL CHECKS PASSED" -ForegroundColor Green
exit 0
