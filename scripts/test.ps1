<#
.SYNOPSIS
    Runs static checks, Lua 5.1 compilation checks, and unit tests for WoW: Forever addons.
.PARAMETER InstallLua
    Downloads official LuaBinaries Lua 5.1.5 (Win64) into gitignored tools/lua51/.
.PARAMETER SkipStatic
    Skips PowerShell static checks and runs only Lua 5.1 compilation + unit tests.
#>
[CmdletBinding()]
param(
    [switch]$InstallLua,
    [switch]$SkipStatic
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$repoRoot = Split-Path -Parent $PSScriptRoot
$toolsDir = Join-Path $repoRoot "tools\lua51"
$localLuaExe = Join-Path $toolsDir "lua51.exe"

function Resolve-Lua51 {
    if (Test-Path $localLuaExe) {
        return $localLuaExe
    }
    foreach ($candidate in @("lua5.1", "lua51", "luajit")) {
        $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
        if ($cmd) {
            return $cmd.Source
        }
    }
    $luaCmd = Get-Command "lua" -ErrorAction SilentlyContinue
    if ($luaCmd) {
        $ver = & $luaCmd.Source -v 2>&1
        if ($ver -match "Lua 5\.1") {
            return $luaCmd.Source
        }
    }
    return $null
}

if ($InstallLua) {
    $releaseBase = "https://github.com/dyne/luabinaries/releases/download/54f813a"
    Write-Host "Downloading modern Lua 5.1.5 (Win64 MinGW) from dyne/luabinaries..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
    foreach ($file in @("lua51.exe", "lua51.dll")) {
        & curl.exe -fsSL -o (Join-Path $toolsDir $file) "$releaseBase/$file"
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to download $file from $releaseBase"
        }
    }
    Write-Host "Installed Lua 5.1.5 to $localLuaExe" -ForegroundColor Green
}

$failures = 0

if (-not $SkipStatic) {
    Write-Host "`n=== Static Checks ===" -ForegroundColor Cyan

    # 1. Verify every .toc references only files that exist on disk
    $tocFiles = @(Get-ChildItem (Join-Path $repoRoot "addons") -Recurse -Filter "*.toc")
    foreach ($toc in $tocFiles) {
        $addonDir = $toc.DirectoryName
        $entries = @(Get-Content $toc.FullName | Where-Object { $_ -and -not $_.TrimStart().StartsWith("#") })
        foreach ($entry in $entries) {
            $rel = $entry.Trim()
            $target = Join-Path $addonDir $rel
            if (-not (Test-Path $target)) {
                Write-Host "  FAIL: $($toc.Name) references missing file: $rel" -ForegroundColor Red
                $failures++
            }
        }
        Write-Host "  PASS: $($toc.Name) ($($entries.Count) files verified)" -ForegroundColor Green
    }

    # 2. Scan addon source files for Lua 5.2+ constructs forbidden in WoW Lua 5.1
    $luaFiles = @(Get-ChildItem (Join-Path $repoRoot "addons") -Recurse -Filter "*.lua" | Where-Object { $_.FullName -match '\\src\\' })
    foreach ($f in $luaFiles) {
        $lines = Get-Content $f.FullName
        $lineNo = 0
        foreach ($raw in $lines) {
            $lineNo++
            $code = $raw -replace '--.*$', ''
            $code = $code -replace '"([^"\\]|\\.)*"', '""'
            $code = $code -replace "'([^'\\]|\\.)*'", "''"
            if ($code -match '\btable\.unpack\b') {
                Write-Host "  FAIL: $($f.Name):$lineNo uses Lua 5.2+ table.unpack (use unpack)" -ForegroundColor Red
                $failures++
            }
            if ($code -match '\bgoto\s+[A-Za-z_]') {
                Write-Host "  FAIL: $($f.Name):$lineNo uses Lua 5.2+ goto" -ForegroundColor Red
                $failures++
            }
        }
    }
    if ($failures -eq 0) {
        Write-Host "  PASS: Lua 5.1 compatibility scan ($($luaFiles.Count) files)" -ForegroundColor Green
    }
}

$luaExe = Resolve-Lua51
if (-not $luaExe) {
    Write-Host "`nLua 5.1 runtime not found." -ForegroundColor Yellow
    Write-Host "Run '.\scripts\test.ps1 -InstallLua' once to download Lua 5.1.5 into gitignored tools/lua51/." -ForegroundColor Yellow
    if ($failures -gt 0) {
        exit 1
    }
    exit 2
}

Write-Host "`n=== Lua 5.1 Compile + Unit Tests ($luaExe) ===" -ForegroundColor Cyan
$runner = Join-Path $repoRoot "scripts\lib\run_tests.lua"
Push-Location $repoRoot
try {
    & $luaExe $runner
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
