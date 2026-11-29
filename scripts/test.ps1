<#
.SYNOPSIS
    Runs static checks, Lua 5.1 compilation checks, and unit tests for WoW: Forever addons.
.DESCRIPTION
    Cross-platform (Windows PowerShell 5.1 and PowerShell 7 on Windows/Linux/macOS).
    On Windows, use -InstallLua once to download a Lua 5.1.5 runtime into gitignored tools/lua51/.
    On Linux/macOS, install Lua 5.1 via your package manager (e.g. `apt-get install lua5.1`).
.PARAMETER InstallLua
    Downloads Lua 5.1.5 (Win64) into gitignored tools/lua51/ and verifies SHA256 checksums. Windows only.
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

$onWindows = [System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT
$repoRoot = Split-Path -Parent $PSScriptRoot
$addonsRoot = Join-Path $repoRoot "addons"
$toolsDir = Join-Path (Join-Path $repoRoot "tools") "lua51"
$localLuaExe = Join-Path $toolsDir "lua51.exe"

# Pinned Lua 5.1.5 Win64 build and its expected checksums.
$luaReleaseBase = "https://github.com/dyne/luabinaries/releases/download/54f813a"
$luaReleaseHashes = @{
    "lua51.exe" = "728C57187E159B1EB95A3A98FCB66911978741C212A8FAEACD483895A90B6C42"
    "lua51.dll" = "736F78462FD68EB0D687FB41844FD7E16B141BE3235A3DD2DA20C4A9295B7A62"
}

# Repo-relative path with forward slashes (works on every OS and in Lua's loadfile).
function Get-RelativePath([string]$fullPath) {
    return $fullPath.Substring($repoRoot.Length).TrimStart('\', '/').Replace('\', '/')
}

function Resolve-Lua51 {
    if ($onWindows -and (Test-Path $localLuaExe)) {
        return $localLuaExe
    }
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
    return $null
}

if ($InstallLua) {
    if (-not $onWindows) {
        throw "-InstallLua downloads Windows binaries. On Linux/macOS install Lua 5.1 via your package manager (e.g. 'sudo apt-get install lua5.1')."
    }
    Write-Host "Downloading Lua 5.1.5 (Win64 MinGW) from dyne/luabinaries..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
    foreach ($file in $luaReleaseHashes.Keys) {
        $dest = Join-Path $toolsDir $file
        & curl.exe -fsSL -o $dest "$luaReleaseBase/$file"
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to download $file from $luaReleaseBase"
        }
        $actual = (Get-FileHash -Algorithm SHA256 $dest).Hash
        if ($actual -ne $luaReleaseHashes[$file]) {
            Remove-Item $dest -Force
            throw "Checksum mismatch for $file (expected $($luaReleaseHashes[$file]), got $actual)"
        }
    }
    Write-Host "Installed Lua 5.1.5 to $localLuaExe (checksums verified)" -ForegroundColor Green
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
    Write-Host "`nLua 5.1 runtime not found." -ForegroundColor Yellow
    if ($onWindows) {
        Write-Host "Run '.\scripts\test.ps1 -InstallLua' once to download Lua 5.1.5 into gitignored tools/lua51/." -ForegroundColor Yellow
    } else {
        Write-Host "Install Lua 5.1 (e.g. 'sudo apt-get install lua5.1') and re-run." -ForegroundColor Yellow
    }
    if ($failures -gt 0) {
        exit 1
    }
    exit 2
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
        foreach ($f in @(Get-ChildItem $testsDir -Recurse -Filter "test_*.lua" | Sort-Object FullName)) {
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
