<#
.SYNOPSIS
    Query or update the local World of Warcraft: Forever DB2 spell snapshot (docs/db2/SpellName.csv).

.DESCRIPTION
    Searches the committed offline WoW: Forever SpellName DB2 CSV sourced from
    https://wago.tools/db2 so developers and AI assistants can look up canonical
    numeric spell IDs instead of relying on fragile string-contains checks.

.EXAMPLE
    .\scripts\query-spells.ps1 -Search "Campfire"
    Search spells whose Name_lang contains "Campfire".

.EXAMPLE
    .\scripts\query-spells.ps1 -Search "^(Food|Drink)$" -Regex
    Search spells using a regular expression.

.EXAMPLE
    .\scripts\query-spells.ps1 -Id 7353, 1229739, 1229741
    Look up exact spell IDs.

.EXAMPLE
    .\scripts\query-spells.ps1 -Meta
    Display snapshot build, product, date, and row count metadata.

.EXAMPLE
    .\scripts\query-spells.ps1 -Update
    Download the latest wowf SpellName.csv from Wago.tools and update docs/db2/metadata.json.
#>
[CmdletBinding(DefaultParameterSetName = 'Search')]
param(
    [Parameter(ParameterSetName = 'Search', Mandatory, Position = 0)]
    [string]$Search,

    [Parameter(ParameterSetName = 'Search')]
    [switch]$Regex,

    [Parameter(ParameterSetName = 'Id', Mandatory)]
    [int[]]$Id,

    [Parameter(ParameterSetName = 'Meta', Mandatory)]
    [switch]$Meta,

    [Parameter(ParameterSetName = 'Update', Mandatory)]
    [switch]$Update,

    [Parameter(ParameterSetName = 'Update')]
    [string]$Build,

    [Parameter(ParameterSetName = 'Update')]
    [switch]$IncludeEffects,

    [int]$Limit = 50
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path (Join-Path $PSScriptRoot 'lib') 'WoWForever.psm1') -Force

$RepoRoot = Get-RepoRoot
$Db2Dir = Join-Path (Join-Path $RepoRoot 'docs') 'db2'
$SpellNamePath = Join-Path $Db2Dir 'SpellName.csv'
$SpellEffectPath = Join-Path $Db2Dir 'SpellEffect.csv'
$MetaPath = Join-Path $Db2Dir 'metadata.json'

if ($Update) {
    New-Item -ItemType Directory -Force -Path $Db2Dir | Out-Null

    $targetBuild = $Build
    if (-not $targetBuild) {
        Write-Host 'Checking latest wowf build on https://wago.tools/api/builds ...' -ForegroundColor Cyan
        $builds = Invoke-RestMethod -Uri 'https://wago.tools/api/builds' -UseBasicParsing
        if (-not $builds.PSObject.Properties['wowf'] -or $builds.wowf.Count -eq 0) {
            throw 'No wowf builds returned by https://wago.tools/api/builds'
        }
        $targetBuild = [string]$builds.wowf[0].version
    }

    $spellNameUrl = "https://wago.tools/db2/SpellName/csv?build=$targetBuild"
    Write-Host "Downloading docs/db2/SpellName.csv ($targetBuild) from $spellNameUrl ..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $spellNameUrl -OutFile $SpellNamePath -UseBasicParsing

    $rowCount = ((Get-Content -LiteralPath $SpellNamePath | Measure-Object -Line).Lines) - 1
    if ($rowCount -lt 0) { $rowCount = 0 }

    $metaObj = [ordered]@{
        product   = 'wowf'
        build     = $targetBuild
        interface = 16001
        source    = $spellNameUrl
        updatedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        tables    = [ordered]@{
            SpellName = [ordered]@{
                file = 'SpellName.csv'
                rows = $rowCount
            }
        }
    }

    if ($IncludeEffects) {
        $spellEffectUrl = "https://wago.tools/db2/SpellEffect/csv?build=$targetBuild"
        Write-Host "Downloading local docs/db2/SpellEffect.csv ($targetBuild) from $spellEffectUrl ..." -ForegroundColor Cyan
        Invoke-WebRequest -Uri $spellEffectUrl -OutFile $SpellEffectPath -UseBasicParsing
    }

    ($metaObj | ConvertTo-Json -Depth 5) + "`n" | Set-Content -LiteralPath $MetaPath -Encoding UTF8
    Write-Host ("Updated docs/db2/SpellName.csv to wowf {0} ({1} spells, updated {2})" -f $targetBuild, $rowCount, $metaObj.updatedAt) -ForegroundColor Green
    exit 0
}

if ($Meta) {
    if (-not (Test-Path -LiteralPath $MetaPath -PathType Leaf)) {
        throw "DB2 metadata not found at $MetaPath. Run '.\scripts\query-spells.ps1 -Update' to generate it."
    }
    $metaData = Get-Content -LiteralPath $MetaPath -Raw | ConvertFrom-Json
    Write-Host ("Product:   {0}" -f $metaData.product)
    Write-Host ("Build:     {0} (Interface {1})" -f $metaData.build, $metaData.interface)
    Write-Host ("UpdatedAt: {0}" -f $metaData.updatedAt)
    Write-Host ("Source:    {0}" -f $metaData.source)
    if ($metaData.tables -and $metaData.tables.SpellName) {
        Write-Host ("SpellName: {0} ({1} rows)" -f $metaData.tables.SpellName.file, $metaData.tables.SpellName.rows)
    }
    exit 0
}

if (-not (Test-Path -LiteralPath $SpellNamePath -PathType Leaf)) {
    throw "Local SpellName DB2 CSV not found at $SpellNamePath. Run '.\scripts\query-spells.ps1 -Update' to download it."
}

$rows = Import-Csv -LiteralPath $SpellNamePath

if ($Id) {
    $idSet = @{}
    foreach ($i in $Id) { $idSet[[string]$i] = $true }
    $hits = @($rows | Where-Object { $idSet.ContainsKey($_.ID) } | Sort-Object { [int]$_.ID })
    if ($hits.Count -eq 0) {
        Write-Host "No spells found for ID(s): $($Id -join ', ')" -ForegroundColor Yellow
        exit 1
    }
    foreach ($h in $hits) {
        Write-Host ("{0}`t{1}" -f $h.ID, $h.Name_lang)
    }
    exit 0
}

$hits = if ($Regex) {
    @($rows | Where-Object { $_.Name_lang -match $Search })
} else {
    $needle = $Search.ToLowerInvariant()
    @($rows | Where-Object { $_.Name_lang -and $_.Name_lang.ToLowerInvariant().Contains($needle) })
}

if ($hits.Count -eq 0) {
    Write-Host "No spells matching '$Search'." -ForegroundColor Yellow
    exit 1
}

$sorted = @($hits | Sort-Object { [int]$_.ID })
$shown = @($sorted | Select-Object -First $Limit)
Write-Host ("Matches ({0} total, showing {1}):" -f $sorted.Count, $shown.Count) -ForegroundColor Cyan
foreach ($h in $shown) {
    Write-Host ("  {0}`t{1}" -f $h.ID, $h.Name_lang)
}
