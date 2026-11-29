<#
.SYNOPSIS
    Installs Lua 5.1 (PUC-Rio, LuaBinaries 5.1.5 Win64) for running scripts/test.ps1 on Windows.

.DESCRIPTION
    WoW: Forever addons run on Lua 5.1, and CI (.github/workflows/test.yml) tests with apt's lua5.1.
    This script downloads the matching official LuaBinaries build, extracts it to a per-user folder
    (no admin required), and adds that folder to your user PATH.

    The executable is named lua5.1.exe, so it coexists with any other Lua (e.g. winget's Lua 5.4 lua.exe).

.PARAMETER InstallDir
    Where to install. Default: %LOCALAPPDATA%\Programs\Lua51

.PARAMETER Force
    Reinstall even if a Lua 5.1 interpreter is already available.

.PARAMETER NoPath
    Don't modify the user PATH (scripts/test.ps1 still finds the default InstallDir automatically).

.EXAMPLE
    .\scripts\install-lua.ps1
    .\scripts\test.ps1
#>
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA "Programs\Lua51"),
    [switch]$Force,
    [switch]$NoPath
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # Invoke-WebRequest is far faster without the progress bar

$LuaVersion = "5.1.5"
$DownloadUrl = "https://sourceforge.net/projects/luabinaries/files/$LuaVersion/Tools%20Executables/lua-${LuaVersion}_Win64_bin.zip/download"
$ExeName = "lua5.1.exe"

function Get-LuaVersion([string]$exe) {
    # lua -v writes to stderr; Windows PowerShell 5.1 turns that into a terminating error under "Stop"
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        return "$(& $exe -v 2>&1)"
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Test-Lua51([string]$exe) {
    if (-not $exe -or -not (Test-Path $exe)) { return $false }
    return ((Get-LuaVersion $exe) -match "Lua 5\.1")
}

# 1. Already installed?
$targetExe = Join-Path $InstallDir $ExeName
if (-not $Force) {
    $existing = $null
    foreach ($candidate in @("lua5.1", "lua51", "luajit")) {
        $cmd = Get-Command $candidate -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { $existing = $cmd.Source; break }
    }
    if (-not $existing -and (Test-Lua51 $targetExe)) {
        $existing = $targetExe
    }
    if ($existing) {
        Write-Host "Lua 5.1 already available: $existing" -ForegroundColor Green
        Write-Host "  $(Get-LuaVersion $existing)"
        Write-Host "Use -Force to reinstall."
        exit 0
    }
}

# 2. Download
$tempZip = Join-Path ([System.IO.Path]::GetTempPath()) "lua-${LuaVersion}_Win64_bin.zip"
Write-Host "Downloading Lua $LuaVersion (LuaBinaries Win64)..." -ForegroundColor Cyan
Write-Host "  $DownloadUrl"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
# SourceForge serves the file directly (instead of an HTML mirror page) to non-browser user agents
Invoke-WebRequest -Uri $DownloadUrl -OutFile $tempZip -UserAgent "Wget" -MaximumRedirection 10 -UseBasicParsing

# Sanity check: must be a zip (PK header), not an HTML error page
$header = [System.IO.File]::ReadAllBytes($tempZip) | Select-Object -First 2
if ($header.Count -lt 2 -or $header[0] -ne 0x50 -or $header[1] -ne 0x4B) {
    Remove-Item $tempZip -ErrorAction SilentlyContinue
    throw "Download did not return a zip file (SourceForge may have served an HTML page). Try again, or download manually from https://luabinaries.sourceforge.net/ and extract into $InstallDir"
}

# 3. Extract
Write-Host "Installing to $InstallDir" -ForegroundColor Cyan
if (Test-Path $InstallDir) {
    Remove-Item (Join-Path $InstallDir "*") -Recurse -Force
} else {
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
}
Expand-Archive -Path $tempZip -DestinationPath $InstallDir -Force
Remove-Item $tempZip -ErrorAction SilentlyContinue

if (-not (Test-Lua51 $targetExe)) {
    throw "Install finished but $targetExe does not report Lua 5.1."
}

# 4. PATH
if (-not $NoPath) {
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $parts = @($userPath -split ";" | Where-Object { $_ -ne "" })
    if ($parts -notcontains $InstallDir) {
        [Environment]::SetEnvironmentVariable("Path", (($parts + $InstallDir) -join ";"), "User")
        Write-Host "Added $InstallDir to your user PATH." -ForegroundColor Cyan
    }
    if (($env:Path -split ";") -notcontains $InstallDir) {
        $env:Path = "$env:Path;$InstallDir"
    }
}

Write-Host ""
Write-Host "Installed: $(Get-LuaVersion $targetExe)" -ForegroundColor Green
Write-Host "Run tests with: .\scripts\test.ps1"
if (-not $NoPath) {
    Write-Host "(Open a new terminal for the PATH change to apply to other shells.)" -ForegroundColor DarkGray
}
