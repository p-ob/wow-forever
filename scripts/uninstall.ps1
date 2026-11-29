<#
.SYNOPSIS
    Uninstalls WoW Forever addons installed from this repository.

.DESCRIPTION
    Removes one or more installed addons (directory junctions or copied folders)
    from your World of Warcraft: Forever AddOns folder without touching the source
    files in this repository.

    The destination AddOns directory is resolved in the following order:
      1. -AddOnsDir parameter
      2. WOW_FOREVER_ADDONS_DIR environment variable
      3. Auto-detection via Windows registry and common install paths across fixed drives

.EXAMPLE
    .\scripts\uninstall.ps1 helloworld
    Removes the 'helloworld' addon from WoW Forever.

.EXAMPLE
    .\scripts\uninstall.ps1 -All
    Removes all addons defined in this repository from WoW Forever.

.EXAMPLE
    .\scripts\uninstall.ps1 helloworld -AddOnsDir "D:\Games\World of Warcraft\_forever_\Interface\AddOns"
    Removes the 'helloworld' addon from a custom WoW Forever AddOns path.

.EXAMPLE
    .\scripts\uninstall.ps1 helloworld -WhatIf
    Previews what would be removed without making any changes.
#>
[CmdletBinding(DefaultParameterSetName = 'Named', SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'Named')]
    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        Import-Module (Join-Path $PSScriptRoot 'lib\WoWForever.psm1') -ErrorAction SilentlyContinue
        Get-AddonCompletions -WordToComplete $wordToComplete
    })]
    [string[]]$Addon,

    [Parameter(Mandatory = $true, ParameterSetName = 'All')]
    [switch]$All,

    [Parameter(ParameterSetName = 'Named')]
    [Parameter(ParameterSetName = 'All')]
    [Alias('Destination', 'Target')]
    [string]$AddOnsDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'lib\WoWForever.psm1') -Force

$selectedAddons = @(Resolve-SelectedAddons -Addon $Addon -All:$All)
$targetAddOnsDir = Resolve-TargetAddOnsDir -ExplicitPath $AddOnsDir
Write-Host "Target AddOns directory: $targetAddOnsDir" -ForegroundColor Cyan

foreach ($addonDir in $selectedAddons) {
    $name = $addonDir.Name
    $destPath = Join-Path $targetAddOnsDir $name

    if (-not (Test-Path -LiteralPath $destPath)) {
        Write-Host "[$name] Not installed at $destPath (skipping)." -ForegroundColor Yellow
        continue
    }

    $kind = if (Test-IsReparsePoint -Path $destPath) { 'junction' } else { 'directory' }
    if ($PSCmdlet.ShouldProcess($destPath, "Remove $kind")) {
        Remove-DirectoryOrJunction -Path $destPath
        Write-Host "[$name] Removed $kind from $destPath" -ForegroundColor Green
    }
}
