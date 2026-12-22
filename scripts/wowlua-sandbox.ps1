<#
.SYNOPSIS
    Launches the local interactive WoW: Forever browser sandbox and Admin Console powered by @wowlua/web.
.DESCRIPTION
    Starts `sandbox/server.mjs`, which serves addons directly from `addons/<Name>/src/` and `libs/`
    (without writing `wowlua.json` into any addon folder) into a live 60 FPS WebGPU/WebGL2 emulated
    WoW: Forever (`camelot`) client with an Admin Console for time-skips, world events, peer/social
    simulation, and a live Lua/`mock` console.

    Automatically runs `npm install` inside `sandbox/` on first run if `@wowlua/web` is not installed.
.PARAMETER Addon
    Optional addon name to pre-select in the sandbox (e.g. Azerotchi, Squawker, Harvester).
.PARAMETER Port
    Local TCP port for the sandbox server (default: 4173).
.PARAMETER NoOpen
    Start the server without opening the default browser automatically.
.PARAMETER Install
    Force `npm install` inside `sandbox/` before starting.
.PARAMETER RepoRoot
    Optional alternate repository/worktree root whose `addons/` and `libs/` directories should be served.
.EXAMPLE
    .\scripts\wowlua-sandbox.ps1 -Addon Azerotchi
.EXAMPLE
    .\scripts\wowlua-sandbox.ps1 -Addon Squawker -Port 4174 -NoOpen
#>
[CmdletBinding()]
param(
    [string]$Addon = "",
    [int]$Port = 4173,
    [switch]$NoOpen,
    [switch]$Install,
    [string]$RepoRoot = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scriptRepoRoot = Split-Path -Parent $PSScriptRoot
$sandboxDir = Join-Path $scriptRepoRoot "sandbox"
$serverScript = Join-Path $sandboxDir "server.mjs"
$wasmPath = Join-Path $sandboxDir "node_modules/@wowlua/web/pkg/wowlua_web_bg.wasm"

if (-not (Test-Path -LiteralPath $serverScript -PathType Leaf)) {
    throw "Sandbox server not found at $serverScript"
}

$nodeCmd = Get-Command "node" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $nodeCmd) {
    throw "Node.js (v18+) is required to run the WoW: Forever Sandbox. Install Node.js and retry."
}

if ($Install -or -not (Test-Path -LiteralPath $wasmPath -PathType Leaf)) {
    Write-Host "Installing @wowlua/web in sandbox/ (one-time download)..." -ForegroundColor Cyan
    & npm --prefix $sandboxDir install
    if ($LASTEXITCODE -ne 0) {
        throw "npm install failed in $sandboxDir (exit code $LASTEXITCODE)"
    }
}

$targetRepo = if ($RepoRoot) { (Resolve-Path -LiteralPath $RepoRoot).Path } else { $scriptRepoRoot }
$url = "http://127.0.0.1:$Port"
if ($Addon) {
    $url = "$url/?addon=$([Uri]::EscapeDataString($Addon))"
}

$isHeadlessLinux = (Test-Path Variable:IsLinux) -and $IsLinux -and (-not $env:DISPLAY) -and (-not $env:WAYLAND_DISPLAY)
if (-not $NoOpen -and -not $isHeadlessLinux) {
    Start-Job -ScriptBlock {
        param($targetUrl)
        Start-Sleep -Milliseconds 900
        Start-Process $targetUrl
    } -ArgumentList $url | Out-Null
}

$nodeArgs = @($serverScript, "--port", "$Port", "--repo", $targetRepo)
if ($Addon) {
    $nodeArgs += @("--addon", $Addon)
}

Write-Host "Starting WoW: Forever Sandbox at $url" -ForegroundColor Green
Write-Host "Press Ctrl+C to stop." -ForegroundColor DarkGray
& $nodeCmd.Source @nodeArgs
