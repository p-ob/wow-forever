<#
.SYNOPSIS
    Extracts #FF00FF chroma-keyed Storybook wearable cosmetics (front, side, back) and packs
    them into addons/Azerotchi/src/Textures/cosmetics_storybook.tga (4x16 atlas of 64x64 cells,
    RLE Type-10 TGA, 2px transparent gutters).
#>
[CmdletBinding()]
param(
    [int]$CellSize = 64,
    [int]$GutterPx = 2
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

# Reuse StorybookCutoutBaker's chroma-key extractor & RLE Type-10 TGA encoder
$bakerPath = Join-Path $PSScriptRoot "bake_storybook_sheet.ps1"
if (-not ("StorybookCutoutBaker" -as [type])) {
    & $bakerPath -SelfTest | Out-Null
}

$artDir = $PSScriptRoot
$cosDir = Join-Path $artDir "cosmetics"
$outPath = Join-Path (Join-Path (Split-Path -Parent $artDir) "src\Textures") "cosmetics_storybook.tga"

$cols = 4
$rows = 16
$atlas = [System.Drawing.Bitmap]::new($cols * $CellSize, $rows * $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$ga = [System.Drawing.Graphics]::FromImage($atlas)
$ga.Clear([System.Drawing.Color]::Transparent)
$ga.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$ga.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$ga.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

function Stamp-CosmeticCell([System.Drawing.Bitmap]$part, [int]$cellIdx, [double]$fillRatio = 0.86, [double]$yAlign = 0.5) {
    $inner = $CellSize - ($GutterPx * 2)
    $maxDim = $inner * $fillRatio
    $sc = [Math]::Min($maxDim / $part.Width, $maxDim / $part.Height)
    $dw = [Math]::Max(1, [int][Math]::Round($part.Width * $sc))
    $dh = [Math]::Max(1, [int][Math]::Round($part.Height * $sc))

    $cellBmp = [System.Drawing.Bitmap]::new($CellSize, $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gc = [System.Drawing.Graphics]::FromImage($cellBmp)
    $gc.Clear([System.Drawing.Color]::Transparent)
    $gc.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $gc.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $gc.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $ox = [int][Math]::Floor(($CellSize - $dw) / 2.0)
    $oy = $GutterPx + [int][Math]::Floor(($inner - $dh) * $yAlign)
    $gc.DrawImage($part, [System.Drawing.Rectangle]::new($ox, $oy, $dw, $dh))
    $gc.Dispose()

    [StorybookCutoutBaker]::EnforceTransparentGutter($cellBmp, $GutterPx)

    $c = $cellIdx % $cols
    $r = [int][Math]::Floor($cellIdx / $cols)
    $ga.DrawImage($cellBmp, $c * $CellSize, $r * $CellSize, $CellSize, $CellSize)
    $cellBmp.Dispose()
}

$packed = @()
$p1bPath = Join-Path $cosDir "phase1b_cosmetics_master.png"
if (Test-Path -LiteralPath $p1bPath -PathType Leaf) {
    $src = [System.Drawing.Bitmap]::new($p1bPath)
    try {
        # Row 0: dungeon_crown (front=0, side=1, back=2)
        for ($i = 0; $i -lt 3; $i++) {
            $part = [StorybookCutoutBaker]::ExtractMagentaCell($src, $i, 0, 3, 2, 6)
            try { Stamp-CosmeticCell $part $i 0.84 0.50 } finally { $part.Dispose() }
        }
        $packed += "dungeon_crown(0,1,2)"
    } finally {
        $src.Dispose()
    }
}

$scarfPath = Join-Path $cosDir "tavern_scarf_master.png"
if (Test-Path -LiteralPath $scarfPath -PathType Leaf) {
    $srcScarf = [System.Drawing.Bitmap]::new($scarfPath)
    try {
        # Open U-shaped paperdoll neck-wrap scarf (front=4, side=5, back=6)
        for ($i = 0; $i -lt 3; $i++) {
            $part = [StorybookCutoutBaker]::ExtractMagentaCell($srcScarf, $i, 0, 3, 1, 6)
            try { Stamp-CosmeticCell $part (4 + $i) 0.90 0.50 } finally { $part.Dispose() }
        }
        $packed += "tavern_scarf(4,5,6)"
    } finally {
        $srcScarf.Dispose()
    }
}

$ga.Dispose()

if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($atlas, $cols, $rows, $CellSize, $GutterPx)) {
    $atlas.Dispose()
    throw "Transparent gutter verification failed on cosmetics_storybook.tga!"
}

[StorybookCutoutBaker]::SaveTgaRle10($atlas, $outPath)
$atlas.Dispose()

$kb = [Math]::Round((Get-Item -LiteralPath $outPath).Length / 1024.0, 1)
Write-Host ("Packed Storybook cosmetics [{0}] -> {1} ({2} KB, {3}x{4} of {5}px, {6}px transparent gutter)" -f ($packed -join ", "), $outPath, $kb, $cols, $rows, $CellSize, $GutterPx) -ForegroundColor Green
