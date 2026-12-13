<#
.SYNOPSIS
    Installs (or lists) WoW Forever addons from this repository.

.DESCRIPTION
    Links (via directory junction, default) or copies one or more addons from the
    repository's addons/ directory into your World of Warcraft: Forever AddOns folder.

    The destination AddOns directory is resolved in the following order:
      1. -AddOnsDir parameter
      2. WOW_FOREVER_ADDONS_DIR environment variable
      3. Auto-detection via Windows registry and common install paths across fixed drives

.EXAMPLE
    .\scripts\install.ps1 helloworld
    Links the 'helloworld' addon into WoW Forever using a directory junction.

.EXAMPLE
    .\scripts\install.ps1 helloworld -Copy
    Copies the 'helloworld' addon into WoW Forever instead of creating a junction.

.EXAMPLE
    .\scripts\install.ps1 -All
    Links all addons in the addons/ folder.

.EXAMPLE
    .\scripts\install.ps1 helloworld -AddOnsDir "D:\Games\World of Warcraft\_forever_\Interface\AddOns"
    Installs to a custom WoW Forever AddOns path.

.EXAMPLE
    .\scripts\install.ps1 -List
    Lists all available addons in this repository.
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

    [Parameter(Mandatory = $true, ParameterSetName = 'List')]
    [switch]$List,

    [Parameter(ParameterSetName = 'Named')]
    [Parameter(ParameterSetName = 'All')]
    [switch]$Copy,

    [Parameter(ParameterSetName = 'Named')]
    [Parameter(ParameterSetName = 'All')]
    [switch]$Uninstall,

    [Parameter(ParameterSetName = 'Named')]
    [Parameter(ParameterSetName = 'All')]
    [switch]$Force,

    [Parameter(ParameterSetName = 'Named')]
    [Parameter(ParameterSetName = 'All')]
    [Alias('Destination', 'Target')]
    [string]$AddOnsDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'lib\WoWForever.psm1') -Force

# Handle -List
if ($List) {
    $sourceAddonsDir = Get-SourceAddonsDir
    $available = @(Get-AvailableAddons)
    if ($available.Count -eq 0) {
        Write-Host "No addons found in $sourceAddonsDir"
        exit 0
    }
    Write-Host "Available addons in $sourceAddonsDir`:"
    foreach ($dir in $available) {
        $srcPath = Get-AddonSourcePath -AddonDir $dir.FullName
        $tocPath = Join-Path $srcPath "$($dir.Name).toc"
        $status = if (Test-Path -LiteralPath $tocPath) { '' } else { ' (missing .toc)' }
        Write-Host "  - $($dir.Name)$status"
    }
    exit 0
}

if ($Uninstall -and $Copy) {
    throw 'Cannot combine -Uninstall and -Copy.'
}

# Preserve backward compatibility for install.ps1 -Uninstall by delegating to uninstall.ps1
if ($Uninstall) {
    $uninstallScript = Join-Path $PSScriptRoot 'uninstall.ps1'
    $forwardParams = @{}
    if ($All) { $forwardParams['All'] = $true } else { $forwardParams['Addon'] = $Addon }
    if ($PSBoundParameters.ContainsKey('AddOnsDir')) { $forwardParams['AddOnsDir'] = $AddOnsDir }

    $global:LASTEXITCODE = 0
    & $uninstallScript @forwardParams
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    exit 0
}

$selectedAddons = @(Resolve-SelectedAddons -Addon $Addon -All:$All)
$targetAddOnsDir = Resolve-TargetAddOnsDir -ExplicitPath $AddOnsDir
Write-Host "Target AddOns directory: $targetAddOnsDir" -ForegroundColor Cyan

if (-not (Test-Path -LiteralPath $targetAddOnsDir -PathType Container)) {
    if ($PSCmdlet.ShouldProcess($targetAddOnsDir, 'Create AddOns directory')) {
        New-Item -ItemType Directory -Path $targetAddOnsDir -Force | Out-Null
    }
}

$hasErrors = $false
$sharedLibsDir = Get-SharedLibsDir
$libExcludeNames = @('Types.lua', '.DS_Store', 'Thumbs.db', 'Desktop.ini')

function Sync-EmbeddedLibs {
    param(
        [string]$AddonName,
        [string]$SourcePath,
        [string]$TargetRoot,
        [switch]$CopyMode
    )
    $embeddedLibs = @(Get-AddonEmbeddedLibs -SourcePath $SourcePath)
    if ($embeddedLibs.Count -eq 0) {
        return
    }
    $libsContainer = Join-Path $TargetRoot 'Libs'
    if (-not (Test-Path -LiteralPath $libsContainer -PathType Container)) {
        New-Item -ItemType Directory -Path $libsContainer -Force | Out-Null
    }
    foreach ($libName in $embeddedLibs) {
        $libSrc = Resolve-NormalizedPath -Path (Join-Path $sharedLibsDir $libName)
        if (-not (Test-Path -LiteralPath $libSrc -PathType Container)) {
            throw "[$AddonName] Referenced shared library not found: $libSrc"
        }
        $libDest = Join-Path $libsContainer $libName
        if ($CopyMode) {
            if (Test-Path -LiteralPath $libDest) {
                Remove-DirectoryOrJunction -Path $libDest
            }
            New-Item -ItemType Directory -Path $libDest -Force | Out-Null
            $libFiles = @(Get-ChildItem -LiteralPath $libSrc -Recurse -File | Where-Object {
                $rel = $_.FullName.Substring($libSrc.Length).TrimStart('\', '/')
                ($libExcludeNames -notcontains $_.Name) -and ($rel -notmatch '^(?i)tests[\\/]')
            })
            foreach ($f in $libFiles) {
                $rel = $f.FullName.Substring($libSrc.Length).TrimStart('\', '/')
                $destFile = Join-Path $libDest $rel
                $destParent = Split-Path -Parent $destFile
                if (-not (Test-Path -LiteralPath $destParent -PathType Container)) {
                    New-Item -ItemType Directory -Path $destParent -Force | Out-Null
                }
                Copy-Item -LiteralPath $f.FullName -Destination $destFile -Force
            }
            Write-Host "[$AddonName] Bundled lib $libName -> $libDest" -ForegroundColor DarkCyan
        } else {
            if (Test-Path -LiteralPath $libDest) {
                if ((Test-IsReparsePoint -Path $libDest) -and ((Get-ReparseTarget -Path $libDest) -ieq $libSrc)) {
                    continue
                }
                Remove-DirectoryOrJunction -Path $libDest
            }
            New-Item -ItemType Junction -Path $libDest -Target $libSrc | Out-Null
            Write-Host "[$AddonName] Linked lib ${libName}: $libDest -> $libSrc" -ForegroundColor DarkCyan
        }
    }
}

foreach ($addonDir in $selectedAddons) {
    $name = $addonDir.Name
    $sourcePath = Get-AddonSourcePath -AddonDir $addonDir.FullName
    $destPath = Join-Path $targetAddOnsDir $name

    $expectedToc = Join-Path $sourcePath "$name.toc"
    if (-not (Test-Path -LiteralPath $expectedToc -PathType Leaf)) {
        Write-Warning "[$name] Expected .toc file not found at $expectedToc. WoW Forever requires <AddonName>.toc to load the addon."
    }

    if (Test-Path -LiteralPath $destPath) {
        $isJunction = Test-IsReparsePoint -Path $destPath

        # Idempotent shortcut: already linked to this exact addon folder
        if (-not $Copy -and $isJunction -and -not $Force) {
            $existingTarget = Get-ReparseTarget -Path $destPath
            if ($existingTarget -and ($existingTarget -ieq $sourcePath)) {
                if ($PSCmdlet.ShouldProcess($sourcePath, 'Sync embedded library junctions')) {
                    Sync-EmbeddedLibs -AddonName $name -SourcePath $sourcePath -TargetRoot $sourcePath
                }
                Write-Host "[$name] Already linked: $destPath -> $sourcePath" -ForegroundColor Green
                continue
            }
        }

        if (-not $Force) {
            $existingDesc = if ($isJunction) {
                $existingTarget = Get-ReparseTarget -Path $destPath
                if ($existingTarget) { "a junction pointing to '$existingTarget'" } else { 'a junction' }
            } else {
                'a directory'
            }
            Write-Error "[$name] Destination '$destPath' already exists as $existingDesc. Re-run with -Force to replace it." -ErrorAction Continue
            $hasErrors = $true
            continue
        }

        if ($PSCmdlet.ShouldProcess($destPath, 'Remove existing destination')) {
            Remove-DirectoryOrJunction -Path $destPath
        }
    }

    if ($Copy) {
        if ($PSCmdlet.ShouldProcess($destPath, "Copy from $sourcePath")) {
            New-Item -ItemType Directory -Path $destPath -Force | Out-Null
            $srcFiles = @(Get-ChildItem -LiteralPath $sourcePath -Recurse -File | Where-Object {
                $rel = $_.FullName.Substring($sourcePath.Length).TrimStart('\', '/')
                ($libExcludeNames -notcontains $_.Name) -and ($rel -notmatch '^(?i)Libs[\\/]')
            })
            foreach ($f in $srcFiles) {
                $rel = $f.FullName.Substring($sourcePath.Length).TrimStart('\', '/')
                $destFile = Join-Path $destPath $rel
                $destParent = Split-Path -Parent $destFile
                if (-not (Test-Path -LiteralPath $destParent -PathType Container)) {
                    New-Item -ItemType Directory -Path $destParent -Force | Out-Null
                }
                Copy-Item -LiteralPath $f.FullName -Destination $destFile -Force
            }
            Sync-EmbeddedLibs -AddonName $name -SourcePath $sourcePath -TargetRoot $destPath -CopyMode
            Write-Host "[$name] Copied to $destPath" -ForegroundColor Green
        }
    } else {
        if ($PSCmdlet.ShouldProcess($destPath, "Create directory junction to $sourcePath")) {
            Sync-EmbeddedLibs -AddonName $name -SourcePath $sourcePath -TargetRoot $sourcePath
            New-Item -ItemType Junction -Path $destPath -Target $sourcePath | Out-Null
            Write-Host "[$name] Linked: $destPath -> $sourcePath" -ForegroundColor Green
        }
    }
}

if ($hasErrors) {
    exit 1
}
