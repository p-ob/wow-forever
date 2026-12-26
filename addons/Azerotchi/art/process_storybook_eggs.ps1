<#
.SYNOPSIS
    Extracts #FF00FF chroma-keyed Storybook companion eggs (18 species) and bakes a
    4-col x 18-row (512x2304, 128x128 per cell, 2px transparent gutters) animated
    RLE Type-10 TGA sprite sheet at addons/Azerotchi/src/Textures/eggs_storybook.tga.
.DESCRIPTION
    Each egg row has 4 smooth wobble + bounce frames (0: neutral, 1: tilt left -5 deg,
    2: upright tiny bounce +3px, 3: tilt right +5 deg) matching Assets.EGG_ROWS.
#>
[CmdletBinding()]
param(
    [int]$CellSize = 128,
    [int]$GutterPx = 2
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

$bakerPath = Join-Path $PSScriptRoot "bake_storybook_sheet.ps1"
if (-not ("StorybookCutoutBaker" -as [type])) {
    & $bakerPath -SelfTest | Out-Null
}

$artDir  = $PSScriptRoot
$eggDir  = Join-Path $artDir "eggs"
$outPath = Join-Path (Join-Path (Split-Path -Parent $artDir) "src\Textures") "eggs_storybook.tga"

# Canonical 18 rows matching Assets.EGG_ROWS (0..17)
$eggLayout = @(
    @{ id = "gryphon";       sheet = "eggs_sheet1_master.png"; c = 0; r = 0; row = 0 },
    @{ id = "wyvern";        sheet = "eggs_sheet1_master.png"; c = 1; r = 0; row = 1 },
    @{ id = "moonkin";       sheet = "eggs_sheet1_master.png"; c = 2; r = 0; row = 2 },
    @{ id = "whelpling";     sheet = "eggs_sheet1_master.png"; c = 0; r = 1; row = 3 },
    @{ id = "murloc";        sheet = "eggs_sheet1_master.png"; c = 1; r = 1; row = 4 },
    @{ id = "mystery";       sheet = "eggs_sheet1_master.png"; c = 2; r = 1; row = 5 },
    @{ id = "ram";           sheet = "eggs_sheet1_master.png"; c = 0; r = 2; row = 6 },
    @{ id = "clockwork";     sheet = "eggs_sheet1_master.png"; c = 1; r = 2; row = 7 },
    @{ id = "wolf";          sheet = "eggs_sheet1_master.png"; c = 2; r = 2; row = 8 },
    @{ id = "raptor";        sheet = "eggs_sheet2_master.png"; c = 0; r = 0; row = 9 },
    @{ id = "duskbat";       sheet = "eggs_sheet2_master.png"; c = 1; r = 0; row = 10 },
    @{ id = "galestrider";   sheet = "eggs_sheet2_master.png"; c = 2; r = 0; row = 11 },
    @{ id = "gnoll";         sheet = "eggs_sheet2_master.png"; c = 0; r = 1; row = 12 },
    @{ id = "corehound";     sheet = "eggs_sheet2_master.png"; c = 1; r = 1; row = 13 },
    @{ id = "onyxian";       sheet = "eggs_sheet2_master.png"; c = 2; r = 1; row = 14 },
    @{ id = "firelord";      sheet = "eggs_sheet2_master.png"; c = 0; r = 2; row = 15 },
    @{ id = "pug";           sheet = "eggs_sheet2_master.png"; c = 1; r = 2; row = 16 },
    @{ id = "skyborne_bear"; sheet = "eggs_sheet2_master.png"; c = 2; r = 2; row = 17 }
)

# Fail fast if any required egg master sheet is missing so we never overwrite eggs_storybook.tga with blank cells
foreach ($e in $eggLayout) {
    $p = Join-Path $eggDir $e.sheet
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
        throw "Missing required egg master sheet for '$($e.id)': $p"
    }
}

$cols = 4
$rows = 18
$atlas = [System.Drawing.Bitmap]::new($cols * $CellSize, $rows * $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$ga = [System.Drawing.Graphics]::FromImage($atlas)
$ga.Clear([System.Drawing.Color]::Transparent)
$ga.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy

$loadedSheets = @{}
try {
    $packed = @()
    foreach ($e in $eggLayout) {
        $p = Join-Path $eggDir $e.sheet
        if (-not $loadedSheets.ContainsKey($p)) {
            $loadedSheets[$p] = [System.Drawing.Bitmap]::new($p)
        }
        $src = $loadedSheets[$p]
        $part = [StorybookCutoutBaker]::ExtractMagentaCell($src, $e.c, $e.r, 3, 3, 6)
        try {
            $inner = $CellSize - ($GutterPx * 2)
            $maxDim = $inner * 0.78
            $sc = [Math]::Min($maxDim / $part.Width, $maxDim / $part.Height)
            $dw = [float]($part.Width * $sc)
            $dh = [float]($part.Height * $sc)

            # 4 wobble/bounce frames (pivot at bottom center of egg)
            $angles = @(0.0, -5.5, 0.0, 5.5)
            $hops   = @(0.0,  1.0, 4.0, 1.0)
            $sqX    = @(1.0,  1.0, 0.97, 1.0)
            $sqY    = @(1.0,  1.0, 1.04, 1.0)

            for ($f = 0; $f -lt 4; $f++) {
                $cellBmp = [System.Drawing.Bitmap]::new($CellSize, $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
                $gc = [System.Drawing.Graphics]::FromImage($cellBmp)
                $gc.Clear([System.Drawing.Color]::Transparent)
                $footY = [float]($CellSize - $GutterPx - 12.0 - $hops[$f])
                [StorybookCutoutBaker]::DrawCutoutPart($gc, $part, [float]($CellSize * 0.5), $footY, $dw, $dh, 0.5, 0.95, [float]$angles[$f], [float]$sqX[$f], [float]$sqY[$f], $false)
                $gc.Dispose()
                [StorybookCutoutBaker]::EnforceTransparentGutter($cellBmp, $GutterPx)
                $ga.DrawImage($cellBmp, $f * $CellSize, $e.row * $CellSize, $CellSize, $CellSize)
                $cellBmp.Dispose()
            }
            $packed += $e.id
        } finally {
            $part.Dispose()
        }
    }
} finally {
    foreach ($v in $loadedSheets.Values) { $v.Dispose() }
}

$ga.Dispose()

if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($atlas, $cols, $rows, $CellSize, $GutterPx)) {
    $atlas.Dispose()
    throw "Transparent gutter verification failed on eggs_storybook.tga!"
}

[StorybookCutoutBaker]::SaveTgaRle10($atlas, $outPath)
$atlas.Dispose()

$kb = [Math]::Round((Get-Item -LiteralPath $outPath).Length / 1024.0, 1)
Write-Host ("Packed {0} Storybook eggs -> {1} ({2} KB, {3}x{4} of {5}px, {6}px transparent gutter)" -f $packed.Count, $outPath, $kb, $cols, $rows, $CellSize, $GutterPx) -ForegroundColor Green
