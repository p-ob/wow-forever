Set-StrictMode -Version Latest

$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:SourceAddonsDir = Join-Path $script:RepoRoot 'addons'
$script:SharedLibsDir = Join-Path $script:RepoRoot 'libs'

function Get-RepoRoot {
    <#
    .SYNOPSIS
        Returns the absolute path to the repository root directory.
    #>
    [CmdletBinding()]
    param()
    return $script:RepoRoot
}

function Get-SourceAddonsDir {
    <#
    .SYNOPSIS
        Returns the absolute path to the repository's addons/ directory.
    #>
    [CmdletBinding()]
    param()
    return $script:SourceAddonsDir
}

function Get-SharedLibsDir {
    <#
    .SYNOPSIS
        Returns the absolute path to the repository's libs/ directory.
    #>
    [CmdletBinding()]
    param()
    return $script:SharedLibsDir
}

function Get-AddonEmbeddedLibs {
    <#
    .SYNOPSIS
        Parses .toc files in an addon's source directory and returns unique embedded library names referenced under Libs\<Name>\.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$SourcePath
    )
    $libs = @{}
    if (-not (Test-Path -LiteralPath $SourcePath -PathType Container)) {
        return @()
    }
    $tocFiles = @(Get-ChildItem -LiteralPath $SourcePath -Filter '*.toc' -File -ErrorAction SilentlyContinue)
    foreach ($toc in $tocFiles) {
        $lines = Get-Content -LiteralPath $toc.FullName -ErrorAction SilentlyContinue
        foreach ($line in $lines) {
            $trimmed = $line.Trim()
            if (-not $trimmed -or $trimmed.StartsWith('#')) {
                continue
            }
            if ($trimmed -match '^(?i)Libs[\\/]([^\\/]+)[\\/]') {
                $libs[$Matches[1]] = $true
            }
        }
    }
    return @($libs.Keys | Sort-Object)
}

function Resolve-NormalizedPath {
    <#
    .SYNOPSIS
        Resolves and normalizes a filesystem path, stripping Win32 device prefixes and trailing slashes.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    $cleaned = $Path -replace '^(?:\\\\\?\\|\\\?\?\\)', ''
    $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($cleaned)
    return $resolved.TrimEnd('\', '/')
}

function Get-AvailableAddons {
    <#
    .SYNOPSIS
        Returns sorted DirectoryInfo objects for every addon folder under addons/.
    #>
    [CmdletBinding()]
    param()
    if (-not (Test-Path -LiteralPath $script:SourceAddonsDir -PathType Container)) {
        throw "Repository addons directory not found: $($script:SourceAddonsDir)"
    }
    return @(Get-ChildItem -LiteralPath $script:SourceAddonsDir -Directory | Sort-Object Name)
}

function Get-AddonCompletions {
    <#
    .SYNOPSIS
        Produces PowerShell tab-completion results for addon names under addons/.
    #>
    [CmdletBinding()]
    param(
        [string]$WordToComplete = ''
    )
    if (Test-Path -LiteralPath $script:SourceAddonsDir -PathType Container) {
        Get-ChildItem -LiteralPath $script:SourceAddonsDir -Directory |
            Where-Object { $_.Name -like "$WordToComplete*" } |
            ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Name)
            }
    }
}

function Resolve-SelectedAddons {
    <#
    .SYNOPSIS
        Resolves either -All or a list of addon names against the addons/ directory.
    #>
    [CmdletBinding()]
    param(
        [string[]]$Addon,
        [switch]$All
    )
    $availableAddons = @(Get-AvailableAddons)
    $availableNames = @($availableAddons | ForEach-Object { $_.Name })

    if ($All) {
        if ($availableAddons.Count -eq 0) {
            throw "No addons found in $($script:SourceAddonsDir)"
        }
        return $availableAddons
    }

    $selected = @()
    foreach ($rawName in $Addon) {
        $cleanName = $rawName.Trim().TrimEnd('\', '/')
        if ($cleanName -match '^(?:\.[\\/])?addons[\\/](.+)$') {
            $cleanName = $Matches[1]
        }

        $match = $availableAddons | Where-Object { $_.Name -ieq $cleanName } | Select-Object -First 1
        if (-not $match) {
            $listText = if ($availableNames.Count -gt 0) { $availableNames -join ', ' } else { '(none)' }
            throw "Addon '$rawName' was not found in $($script:SourceAddonsDir). Available addons: $listText"
        }
        $selected += $match
    }

    return $selected
}

function Resolve-ForeverAddOnsPathFromCandidate {
    <#
    .SYNOPSIS
        Maps a WoW root, _forever_, sibling flavor, or AddOns path to _forever_\Interface\AddOns.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$CandidatePath
    )
    if ([string]::IsNullOrWhiteSpace($CandidatePath)) {
        return $null
    }

    $trimmed = Resolve-NormalizedPath -Path $CandidatePath.Trim()

    # Direct _forever_\Interface\AddOns path (or custom AddOns folder)
    if ($trimmed -match '(?i)\\Interface\\AddOns$') {
        return $trimmed
    }

    # Passed the _forever_ directory directly
    if ((Split-Path -Leaf $trimmed) -ieq '_forever_') {
        return Join-Path $trimmed 'Interface\AddOns'
    }

    # Passed the World of Warcraft root directory containing _forever_
    $foreverChild = Join-Path $trimmed '_forever_'
    if (Test-Path -LiteralPath $foreverChild -PathType Container) {
        return Join-Path $foreverChild 'Interface\AddOns'
    }

    # Passed a flavor directory like _retail_ whose parent contains _forever_
    $parentDir = Split-Path -Parent $trimmed
    if ($parentDir) {
        $siblingForever = Join-Path $parentDir '_forever_'
        if (Test-Path -LiteralPath $siblingForever -PathType Container) {
            return Join-Path $siblingForever 'Interface\AddOns'
        }
    }

    return $null
}

function Find-WoWForeverAddOnsDir {
    <#
    .SYNOPSIS
        Auto-detects the WoW: Forever Interface\AddOns folder via Windows registry and common drive paths.
    #>
    [CmdletBinding()]
    param()

    $registryChecks = @(
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft'; Value = 'InstallPath' },
        @{ Path = 'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft'; Value = 'InstallPath' },
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\World of Warcraft'; Value = 'InstallLocation' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\World of Warcraft'; Value = 'InstallLocation' }
    )

    foreach ($check in $registryChecks) {
        try {
            if (Test-Path -LiteralPath $check.Path) {
                $props = Get-ItemProperty -LiteralPath $check.Path -ErrorAction SilentlyContinue
                if ($props -and $props.PSObject.Properties[$check.Value]) {
                    $val = $props.($check.Value)
                    if ($val) {
                        $resolved = Resolve-ForeverAddOnsPathFromCandidate -CandidatePath $val
                        if ($resolved) {
                            Write-Verbose "Detected WoW Forever from registry ($($check.Path)): $resolved"
                            return $resolved
                        }
                    }
                }
            }
        } catch {
            Write-Verbose "Registry lookup skipped for $($check.Path): $_"
        }
    }

    $relativeCandidates = @(
        'Program Files (x86)\World of Warcraft\_forever_',
        'Program Files\World of Warcraft\_forever_',
        'Games\World of Warcraft\_forever_',
        'Blizzard\World of Warcraft\_forever_',
        'Battle.net\World of Warcraft\_forever_',
        'World of Warcraft\_forever_',
        'WoW\_forever_'
    )

    $drives = @()
    try {
        $drives = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady })
    } catch {
        Write-Verbose "Drive enumeration failed: $_"
    }

    foreach ($drive in $drives) {
        foreach ($rel in $relativeCandidates) {
            $foreverPath = Join-Path $drive.RootDirectory.FullName $rel
            if (Test-Path -LiteralPath $foreverPath -PathType Container) {
                $resolved = Join-Path $foreverPath 'Interface\AddOns'
                Write-Verbose "Detected WoW Forever on drive $($drive.Name): $resolved"
                return $resolved
            }
        }
    }

    return $null
}

function Resolve-TargetAddOnsDir {
    <#
    .SYNOPSIS
        Resolves the target WoW: Forever AddOns folder from explicit path, WOW_FOREVER_ADDONS_DIR, or auto-detection.
    #>
    [CmdletBinding()]
    param(
        [string]$ExplicitPath
    )

    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        $normalized = Resolve-ForeverAddOnsPathFromCandidate -CandidatePath $ExplicitPath
        if ($normalized) {
            return $normalized
        }
        return Resolve-NormalizedPath -Path $ExplicitPath.Trim()
    }

    if (-not [string]::IsNullOrWhiteSpace($env:WOW_FOREVER_ADDONS_DIR)) {
        $normalized = Resolve-ForeverAddOnsPathFromCandidate -CandidatePath $env:WOW_FOREVER_ADDONS_DIR
        if ($normalized) {
            Write-Verbose "Using WOW_FOREVER_ADDONS_DIR: $normalized"
            return $normalized
        }
        $envPath = Resolve-NormalizedPath -Path $env:WOW_FOREVER_ADDONS_DIR.Trim()
        Write-Verbose "Using WOW_FOREVER_ADDONS_DIR: $envPath"
        return $envPath
    }

    $detected = Find-WoWForeverAddOnsDir
    if ($detected) {
        return $detected
    }

    throw @(
        'Could not automatically locate your WoW Forever AddOns folder (_forever_\Interface\AddOns).'
        'Specify it using -AddOnsDir or set the WOW_FOREVER_ADDONS_DIR environment variable, for example:'
        '  .\scripts\install.ps1 helloworld -AddOnsDir "D:\Games\World of Warcraft\_forever_\Interface\AddOns"'
        '  $env:WOW_FOREVER_ADDONS_DIR = "D:\Games\World of Warcraft\_forever_\Interface\AddOns"'
    ) -join [Environment]::NewLine
}

function Test-IsReparsePoint {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    return [bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
}

function Get-ReparseTarget {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item.PSObject.Properties['Target'] -and $item.Target) {
        $targets = @($item.Target)
        if ($targets.Count -gt 0 -and $targets[0]) {
            return Resolve-NormalizedPath -Path ([string]$targets[0])
        }
    }
    return $null
}

function Get-AddonSourcePath {
    <#
    .SYNOPSIS
        Returns the installable runtime directory for an addon (addons/<Name>/src if present, else addons/<Name>).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$AddonDir
    )
    $srcDir = Join-Path $AddonDir 'src'
    if (Test-Path -LiteralPath $srcDir -PathType Container) {
        return Resolve-NormalizedPath -Path $srcDir
    }
    return Resolve-NormalizedPath -Path $AddonDir
}

function Remove-DirectoryOrJunction {
    <#
    .SYNOPSIS
        Safely deletes a directory junction/symlink (without touching target contents) or recursively deletes a regular directory.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    if (Test-IsReparsePoint -Path $Path) {
        [System.IO.Directory]::Delete($Path, $false)
    } else {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
}

Export-ModuleMember -Function @(
    'Get-RepoRoot',
    'Get-SourceAddonsDir',
    'Get-SharedLibsDir',
    'Get-AddonEmbeddedLibs',
    'Resolve-NormalizedPath',
    'Get-AvailableAddons',
    'Get-AddonSourcePath',
    'Get-AddonCompletions',
    'Resolve-SelectedAddons',
    'Resolve-ForeverAddOnsPathFromCandidate',
    'Find-WoWForeverAddOnsDir',
    'Resolve-TargetAddOnsDir',
    'Test-IsReparsePoint',
    'Get-ReparseTarget',
    'Remove-DirectoryOrJunction'
)
