<#
.SYNOPSIS
    Query or update the local World of Warcraft: Forever API snapshot (docs/api.json).

.DESCRIPTION
    Searches the offline WoW: Forever APIDocumentation dump sourced from
    https://atraeau.github.io/WoW-Addons/api.json so developers and AI assistants
    can verify exact namespaces, functions, events, tables, globals, and CVars
    without guessing.

.EXAMPLE
    .\scripts\query-api.ps1 -Namespace C_Secrets
    List all functions, events, and tables in the C_Secrets namespace.

.EXAMPLE
    .\scripts\query-api.ps1 -Search "Threat"
    Search namespaces, functions, events, and globals matching "Threat".

.EXAMPLE
    .\scripts\query-api.ps1 -Global GetSpellInfo
    Check whether a global function or C_* namespace exists on WoW: Forever.

.EXAMPLE
    .\scripts\query-api.ps1 -Cvar scriptErrors
    Search console commands and CVars matching "scriptErrors".

.EXAMPLE
    .\scripts\query-api.ps1 -Update
    Refresh docs/api.json and types/WowForeverAPI.lua from Atraeau/WoW-Addons.
#>
[CmdletBinding(DefaultParameterSetName = 'Search')]
param(
    [Parameter(ParameterSetName = 'Search', Mandatory, Position = 0)]
    [string]$Search,

    [Parameter(ParameterSetName = 'Namespace', Mandatory)]
    [string]$Namespace,

    [Parameter(ParameterSetName = 'Global', Mandatory)]
    [string]$Global,

    [Parameter(ParameterSetName = 'Cvar', Mandatory)]
    [string]$Cvar,

    [Parameter(ParameterSetName = 'Meta', Mandatory)]
    [switch]$Meta,

    [Parameter(ParameterSetName = 'Update', Mandatory)]
    [switch]$Update,

    [int]$Limit = 30
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path (Join-Path $PSScriptRoot 'lib') 'WoWForever.psm1') -Force

$RepoRoot = Get-RepoRoot
$ApiPath = Join-Path (Join-Path $RepoRoot 'docs') 'api.json'
$TypesPath = Join-Path (Join-Path $RepoRoot 'types') 'WowForeverAPI.lua'

if ($Update) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ApiPath) | Out-Null
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $TypesPath) | Out-Null

    Write-Host 'Downloading docs/api.json from https://atraeau.github.io/WoW-Addons/api.json ...' -ForegroundColor Cyan
    Invoke-WebRequest -Uri 'https://atraeau.github.io/WoW-Addons/api.json' -OutFile $ApiPath -UseBasicParsing

    Write-Host 'Downloading types/WowForeverAPI.lua from Atraeau/WoW-Addons ...' -ForegroundColor Cyan
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/Atraeau/WoW-Addons/main/types/WowForeverAPI.lua' -OutFile $TypesPath -UseBasicParsing

    $updated = Get-Content -LiteralPath $ApiPath -Raw | ConvertFrom-Json
    Write-Host ("Updated to version {0} (interface {1}, build {2}, exported {3})" -f `
        $updated.meta.version, $updated.meta.interface, $updated.meta.build, $updated.meta.exportedAt) -ForegroundColor Green
    exit 0
}

if (-not (Test-Path -LiteralPath $ApiPath -PathType Leaf)) {
    throw "Local API snapshot not found at $ApiPath. Run '.\scripts\query-api.ps1 -Update' to download it."
}

$api = Get-Content -LiteralPath $ApiPath -Raw | ConvertFrom-Json

function Format-ArgList {
    param($Items)
    if (-not $Items -or $Items.Count -eq 0) { return '' }
    $parts = foreach ($item in $Items) {
        $t = if ($item.PSObject.Properties['innerType'] -and $item.innerType) {
            "$($item.type)<$($item.innerType)>"
        } else {
            $item.type
        }
        $opt = if ($item.PSObject.Properties['nilable'] -and $item.nilable) { '?' } else { '' }
        "$($item.name)$opt`: $t"
    }
    return ($parts -join ', ')
}

function Format-FunctionSig {
    param([string]$Ns, $Fn)
    $prefix = if ($Ns) { "$Ns." } else { '' }
    $argsStr = Format-ArgList $Fn.arguments
    $retStr = Format-ArgList $Fn.returns
    if ($retStr) {
        return "$prefix$($Fn.name)($argsStr) -> $retStr"
    }
    return "$prefix$($Fn.name)($argsStr)"
}

if ($Meta) {
    $api.meta | Format-List
    exit 0
}

if ($Namespace) {
    $matches = @($api.systems | Where-Object {
        ($_.PSObject.Properties['namespace'] -and $_.namespace -ieq $Namespace) -or
        ($_.name -ieq $Namespace)
    })
    if ($matches.Count -eq 0) {
        $partial = @($api.systems | Where-Object {
            ($_.PSObject.Properties['namespace'] -and $_.namespace -like "*$Namespace*") -or
            ($_.name -like "*$Namespace*")
        } | Select-Object -First 15)
        Write-Host "No exact namespace match for '$Namespace'." -ForegroundColor Yellow
        if ($partial.Count -gt 0) {
            Write-Host 'Close matches:' -ForegroundColor Cyan
            foreach ($s in $partial) {
                $nsLabel = if ($s.PSObject.Properties['namespace'] -and $s.namespace) { $s.namespace } else { $s.name }
                Write-Host "  - $nsLabel ($($s.name))"
            }
        }
        exit 1
    }

    foreach ($sys in $matches) {
        $nsLabel = if ($sys.PSObject.Properties['namespace'] -and $sys.namespace) { $sys.namespace } else { $sys.name }
        Write-Host "=== $nsLabel ($($sys.name)) ===" -ForegroundColor Cyan
        if ($sys.functions -and $sys.functions.Count -gt 0) {
            Write-Host "`nFunctions ($($sys.functions.Count)):" -ForegroundColor Green
            foreach ($fn in $sys.functions) {
                $fnNs = if ($sys.PSObject.Properties['namespace'] -and $sys.namespace) { $sys.namespace } else { '' }
                Write-Host "  $(Format-FunctionSig -Ns $fnNs -Fn $fn)"
            }
        }
        if ($sys.events -and $sys.events.Count -gt 0) {
            Write-Host "`nEvents ($($sys.events.Count)):" -ForegroundColor Green
            foreach ($ev in $sys.events) {
                $payload = if ($ev.PSObject.Properties['payload']) { Format-ArgList $ev.payload } else { '' }
                Write-Host "  $($ev.literalName)($payload)"
            }
        }
        if ($sys.tables -and $sys.tables.Count -gt 0) {
            Write-Host "`nTables/Enums ($($sys.tables.Count)):" -ForegroundColor Green
            foreach ($tb in $sys.tables) {
                Write-Host "  $($tb.name) [$($tb.type)]"
            }
        }
    }
    exit 0
}

if ($Global) {
    $exact = $api.globals.PSObject.Properties[$Global]
    if ($exact) {
        Write-Host "EXISTS: $Global" -ForegroundColor Green
        if ($exact.Value -is [System.Array]) {
            Write-Host "  Members ($($exact.Value.Count)): $($exact.Value -join ', ')"
        } else {
            Write-Host "  Type: $($exact.Value)"
        }
    } else {
        Write-Host "NOT FOUND as exact global: $Global" -ForegroundColor Yellow
        $similar = @($api.globals.PSObject.Properties | Where-Object { $_.Name -like "*$Global*" } | Select-Object -First $Limit)
        if ($similar.Count -gt 0) {
            Write-Host 'Similar globals:' -ForegroundColor Cyan
            foreach ($p in $similar) {
                $desc = if ($p.Value -is [System.Array]) { "table ($($p.Value.Count) members)" } else { "$($p.Value)" }
                Write-Host "  $($p.Name) [$desc]"
            }
        }
    }
    exit 0
}

if ($Cvar) {
    $hits = @($api.consoleCommands | Where-Object {
        $_.command -like "*$Cvar*" -or ($_.PSObject.Properties['help'] -and $_.help -like "*$Cvar*")
    } | Select-Object -First $Limit)
    if ($hits.Count -eq 0) {
        Write-Host "No console commands or CVars matching '$Cvar'." -ForegroundColor Yellow
        exit 1
    }
    foreach ($c in $hits) {
        $def = if ($c.PSObject.Properties['default'] -and $c.default -ne '') { " (default: $($c.default))" } else { '' }
        $help = if ($c.PSObject.Properties['help'] -and $c.help) { " - $($c.help)" } else { '' }
        Write-Host "[$($c.commandType)] $($c.command)$def$help"
    }
    exit 0
}

# Default: -Search across functions, events, tables, globals
$fnHits = New-Object System.Collections.Generic.List[string]
$evHits = New-Object System.Collections.Generic.List[string]
$tbHits = New-Object System.Collections.Generic.List[string]

foreach ($sys in $api.systems) {
    $ns = if ($sys.PSObject.Properties['namespace'] -and $sys.namespace) { $sys.namespace } else { '' }
    foreach ($fn in $sys.functions) {
        if ($fnHits.Count -lt $Limit -and ($fn.name -like "*$Search*" -or ($ns -and "$ns.$($fn.name)" -like "*$Search*"))) {
            $fnHits.Add((Format-FunctionSig -Ns $ns -Fn $fn))
        }
    }
    foreach ($ev in $sys.events) {
        if ($evHits.Count -lt $Limit -and ($ev.literalName -like "*$Search*" -or $ev.name -like "*$Search*")) {
            $payload = if ($ev.PSObject.Properties['payload']) { Format-ArgList $ev.payload } else { '' }
            $evHits.Add("$($ev.literalName)($payload) [$($sys.name)]")
        }
    }
    foreach ($tb in $sys.tables) {
        if ($tbHits.Count -lt $Limit -and $tb.name -like "*$Search*") {
            $tbHits.Add("$($tb.name) [$($tb.type)] ($($sys.name))")
        }
    }
}

$globalHits = @($api.globals.PSObject.Properties | Where-Object { $_.Name -like "*$Search*" } | Select-Object -First $Limit)

if ($fnHits.Count -gt 0) {
    Write-Host "Functions (showing up to $Limit):" -ForegroundColor Green
    $fnHits | ForEach-Object { Write-Host "  $_" }
}
if ($evHits.Count -gt 0) {
    Write-Host "`nEvents (showing up to $Limit):" -ForegroundColor Green
    $evHits | ForEach-Object { Write-Host "  $_" }
}
if ($tbHits.Count -gt 0) {
    Write-Host "`nTables/Enums (showing up to $Limit):" -ForegroundColor Green
    $tbHits | ForEach-Object { Write-Host "  $_" }
}
if ($globalHits.Count -gt 0) {
    Write-Host "`nGlobals (showing up to $Limit):" -ForegroundColor Green
    foreach ($p in $globalHits) {
        $desc = if ($p.Value -is [System.Array]) { "table ($($p.Value.Count) members)" } else { "$($p.Value)" }
        Write-Host "  $($p.Name) [$desc]"
    }
}
if ($fnHits.Count -eq 0 -and $evHits.Count -eq 0 -and $tbHits.Count -eq 0 -and $globalHits.Count -eq 0) {
    Write-Host "No matches for '$Search'." -ForegroundColor Yellow
}
