<#
.SYNOPSIS
    Packages one or all WoW: Forever addons into CurseForge-ready .zip archives in dist/.
.DESCRIPTION
    Creates dist/<AddonName>-<Version>.zip with a single top-level <AddonName>/ folder
    using POSIX forward-slash entry paths (CurseForge & macOS/Linux/Windows compatible).
    Excludes IDE-only files such as Types.lua.
.EXAMPLE
    .\scripts\package.ps1 Squawker
    .\scripts\package.ps1 -All
#>
[CmdletBinding(DefaultParameterSetName = "Single")]
param(
    [Parameter(ParameterSetName = "Single", Position = 0, Mandatory = $true)]
    [string]$AddonName,

    [Parameter(ParameterSetName = "All")]
    [switch]$All,

    [string]$Version,

    [string]$OutDir = "dist"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$repoRoot = Split-Path -Parent $PSScriptRoot
$addonsRoot = Join-Path $repoRoot "addons"
$libsRoot = Join-Path $repoRoot "libs"
$outPath = if ([System.IO.Path]::IsPathRooted($OutDir)) { $OutDir } else { Join-Path $repoRoot $OutDir }

if (-not (Test-Path $outPath)) {
    New-Item -ItemType Directory -Path $outPath | Out-Null
}

$excludeNames = @("Types.lua", ".DS_Store", "Thumbs.db", "Desktop.ini")

function Package-Addon([string]$name, [string]$versionOverride) {
    $srcDir = Join-Path (Join-Path $addonsRoot $name) "src"
    if (-not (Test-Path $srcDir)) {
        throw "Addon source folder not found: $srcDir"
    }

    $tocPath = Join-Path $srcDir "$name.toc"
    if (-not (Test-Path $tocPath)) {
        throw "TOC file not found: $tocPath"
    }

    $ver = $versionOverride
    if (-not $ver) {
        $verLine = Get-Content $tocPath | Where-Object { $_ -match '^##\s*Version:\s*(.+)$' } | Select-Object -First 1
        if ($verLine -and $verLine -match '^##\s*Version:\s*(.+)$') {
            $ver = $Matches[1].Trim()
        }
    }

    $zipName = if ($ver) { "$name-$ver.zip" } else { "$name.zip" }
    $zipPath = Join-Path $outPath $zipName
    if (Test-Path $zipPath) {
        Remove-Item -LiteralPath $zipPath -Force
    }

    $files = @(Get-ChildItem -Path $srcDir -Recurse -File |
        Where-Object {
            $rel = $_.FullName.Substring($srcDir.Length).TrimStart('\', '/')
            ($excludeNames -notcontains $_.Name) -and ($rel -notmatch '^(?i)Libs[\\/]')
        } |
        Sort-Object FullName)

    # Resolve any embedded shared library files referenced in the TOC under Libs\<LibName>\...
    $embeddedEntries = [System.Collections.Generic.List[object]]::new()
    $seenEmbedded = @{}
    $tocEntries = @(Get-Content $tocPath | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith("#") })
    foreach ($entry in $tocEntries) {
        $rel = $entry.Trim().Replace('\', '/')
        if ($rel -match '^(?i)Libs/([^/]+)/(.+)$') {
            $libName = $Matches[1]
            $libSubPath = $Matches[2]
            $libFile = Join-Path (Join-Path $libsRoot $libName) $libSubPath
            if (-not (Test-Path -LiteralPath $libFile -PathType Leaf)) {
                throw "Embedded library file not found for ${name}: $libFile (referenced as $rel)"
            }
            $zipRel = "Libs/$libName/$libSubPath"
            $key = $zipRel.ToLowerInvariant()
            if (-not $seenEmbedded.ContainsKey($key)) {
                $seenEmbedded[$key] = $true
                $embeddedEntries.Add([PSCustomObject]@{ FullName = $libFile; Rel = $zipRel })
            }
        }
    }

    $zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($srcDir.Length).TrimStart('\', '/').Replace('\', '/')
            $entryName = "$name/$rel"
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zip,
                $f.FullName,
                $entryName,
                [System.IO.Compression.CompressionLevel]::Optimal
            ) | Out-Null
        }
        foreach ($e in $embeddedEntries) {
            $entryName = "$name/$($e.Rel)"
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zip,
                $e.FullName,
                $entryName,
                [System.IO.Compression.CompressionLevel]::Optimal
            ) | Out-Null
        }
    } finally {
        $zip.Dispose()
    }

    $totalFiles = $files.Count + $embeddedEntries.Count
    $sizeKB = [Math]::Round((Get-Item $zipPath).Length / 1KB, 1)
    Write-Host "Packaged $name -> $zipPath ($totalFiles files, ${sizeKB} KB)" -ForegroundColor Green
}

if ($All) {
    $addons = @(Get-ChildItem $addonsRoot -Directory | Sort-Object Name)
    foreach ($a in $addons) {
        Package-Addon $a.Name $Version
    }
} else {
    Package-Addon $AddonName $Version
}
