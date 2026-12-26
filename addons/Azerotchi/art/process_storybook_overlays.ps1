<#
.SYNOPSIS
    Extracts #FF00FF chroma-keyed Storybook reaction, combat-helm, travel, scene & toy overlays and
    packs all 76 cells into addons/Azerotchi/src/Textures/overlays_storybook.tga (4x19 atlas of
    64x64 cells, RLE Type-10 TGA, 2px transparent gutters, #461, #469, #436, #324).
.DESCRIPTION
    Non-worn reaction icons, crafting/gathering benches, tumblers, portals, and VFX are centered
    uniformly inside each 64x64 cell. Worn reaction gear (17:wind, 18:lifering, 19:bubbles,
    24..29:gear_tank..gear_twohand, 50:holiday_winter_hat) is sourced from the 0-degree eye-level
    mannequin-masked wearable masters (plus exterior-only lifering_master.png) and stamped to
    Paperdoll.CANONICAL_RIM[$socket] so ns.Paperdoll lands each item directly on its rig socket.
#>
[CmdletBinding()]
param(
    [int]$CellSize = 64,
    [int]$GutterPx = 2
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

# Canonical contact-rim lines MUST match Paperdoll.CANONICAL_RIM in src/Core/Paperdoll.lua.
$CANONICAL_RIM = @{ crown = 0.78; eyes = 0.50; neck = 0.50; hull = 0.35 }

$artDir = $PSScriptRoot
$bakerPath = Join-Path $artDir "bake_storybook_sheet.ps1"
if (-not ("StorybookCutoutBaker" -as [type])) {
    & $bakerPath -SelfTest | Out-Null
}
if (-not ("StorybookMannequinKeyer" -as [type])) {
    $cosScript = Join-Path $artDir "process_storybook_cosmetics.ps1"
    $raw = Get-Content -LiteralPath $cosScript -Raw
    if ($raw -match "(?s)Add-Type -ReferencedAssemblies @\(`"System\.Drawing`"\) -TypeDefinition @'\r?\n(.*?)\r?\n'@") {
        Add-Type -ReferencedAssemblies @("System.Drawing") -TypeDefinition $Matches[1]
    } else {
        throw "Could not locate StorybookMannequinKeyer in process_storybook_cosmetics.ps1"
    }
}

$ovDir   = Join-Path $artDir "overlays"
$cosDir  = Join-Path $artDir "cosmetics"
$outPath = Join-Path (Join-Path (Split-Path -Parent $artDir) "src\Textures") "overlays_storybook.tga"

$cols = 4
$rows = 19
$inner = $CellSize - ($GutterPx * 2)
$atlas = [System.Drawing.Bitmap]::new($cols * $CellSize, $rows * $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$ga = [System.Drawing.Graphics]::FromImage($atlas)
$ga.Clear([System.Drawing.Color]::Transparent)

function Stamp-CenteredOverlayCell([System.Drawing.Bitmap]$part, [int]$idx, [double]$fillRatio = 0.88) {
    $maxDim = $inner * $fillRatio
    $scale = [Math]::Min($maxDim / $part.Width, $maxDim / $part.Height)
    $dw = [Math]::Max(1, [int][Math]::Round($part.Width * $scale))
    $dh = [Math]::Max(1, [int][Math]::Round($part.Height * $scale))

    $cellBmp = [System.Drawing.Bitmap]::new($CellSize, $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gc = [System.Drawing.Graphics]::FromImage($cellBmp)
    $gc.Clear([System.Drawing.Color]::Transparent)
    $gc.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $gc.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $gc.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $ox = [int][Math]::Floor(($CellSize - $dw) / 2.0)
    $oy = [int][Math]::Floor(($CellSize - $dh) / 2.0)
    $gc.DrawImage($part, [System.Drawing.Rectangle]::new($ox, $oy, $dw, $dh))
    $gc.Dispose()
    [StorybookCutoutBaker]::EnforceTransparentGutter($cellBmp, $GutterPx)

    $dc = $idx % $cols
    $dr = [int][Math]::Floor($idx / $cols)
    $ga.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
    $ga.DrawImage($cellBmp, $dc * $CellSize, $dr * $CellSize, $CellSize, $CellSize)
    $cellBmp.Dispose()
}

function Get-MannequinCellScale([System.Drawing.Bitmap]$part, [double]$ax, [double]$ay, [double]$fillRatio, [string]$socket) {
    $rimPx = $GutterPx + [double]$CANONICAL_RIM[$socket] * $inner
    $halfInnerW = ($inner * $fillRatio) * 0.5
    $above = ($rimPx - $GutterPx) * ([Math]::Min(1.0, $fillRatio + 0.08))
    $below = ($CellSize - $GutterPx) - $rimPx
    $leftExt  = [Math]::Max(1.0, $ax)
    $rightExt = [Math]::Max(1.0, $part.Width - $ax)
    $topExt   = [Math]::Max(1.0, $ay)
    $botExt   = [Math]::Max(0.5, $part.Height - $ay)
    $scX = [Math]::Min($halfInnerW / $leftExt, $halfInnerW / $rightExt)
    $scY = [Math]::Min($above / $topExt, $below / $botExt)
    $scBox = [Math]::Min(($inner * $fillRatio) / $part.Width, ($inner * $fillRatio) / $part.Height)
    return [Math]::Min($scBox, [Math]::Min($scX, $scY))
}

function Stamp-MannequinWornCell([System.Drawing.Bitmap]$srcSheet, [int]$col, [int]$row, [int]$sCols, [int]$sRows, [int]$idx, [double]$fillRatio, [string]$socket, [bool]$isSide, [double]$anchorXBiasFrac = 0.0, [double]$anchorYBiasFrac = 0.0) {
    # Compute the same 3-view uniform scale as process_storybook_cosmetics.ps1 so combat/holiday worn cells in
    # overlays_storybook.tga match cosmetics_storybook.tga to the pixel.
    $uniformSc = 999.0
    for ($vc = 0; $vc -lt $sCols; $vc++) {
        [float]$vax = 0.0; [float]$vay = 0.0
        $vp = [StorybookMannequinKeyer]::ExtractMannequinCell($srcSheet, $vc, $row, $sCols, $sRows, $socket, ($vc -eq 1), [ref]$vax, [ref]$vay, 6)
        try {
            $vAxAdj = if ($vc -eq $col -and $anchorXBiasFrac -ne 0.0) { [double]$vax + ($vp.Width * $anchorXBiasFrac) } else { [double]$vax }
            $vAyAdj = if ($vc -eq $col -and $anchorYBiasFrac -ne 0.0) { [double]$vay + ($vp.Height * $anchorYBiasFrac) } else { [double]$vay }
            $vsc = Get-MannequinCellScale $vp $vAxAdj $vAyAdj $fillRatio $socket
            if ($vsc -lt $uniformSc) { $uniformSc = $vsc }
        } finally {
            $vp.Dispose()
        }
    }
    [float]$ax = 0.0; [float]$ay = 0.0
    $part = [StorybookMannequinKeyer]::ExtractMannequinCell($srcSheet, $col, $row, $sCols, $sRows, $socket, $isSide, [ref]$ax, [ref]$ay, 6)
    try {
        if ($anchorXBiasFrac -ne 0.0) {
            $ax = [float]([double]$ax + ($part.Width * $anchorXBiasFrac))
        }
        if ($anchorYBiasFrac -ne 0.0) {
            $ay = [float]([double]$ay + ($part.Height * $anchorYBiasFrac))
        }
        $rimPx = $GutterPx + [double]$CANONICAL_RIM[$socket] * $inner
        $sc = $uniformSc

        $dw = [Math]::Max(1, [int][Math]::Round($part.Width * $sc))
        $dh = [Math]::Max(1, [int][Math]::Round($part.Height * $sc))
        $ox = [int][Math]::Round(($CellSize * 0.5) - ([double]$ax * $sc))
        $oy = [int][Math]::Round($rimPx - ([double]$ay * $sc))

        $cellBmp = [System.Drawing.Bitmap]::new($CellSize, $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $gc = [System.Drawing.Graphics]::FromImage($cellBmp)
        $gc.Clear([System.Drawing.Color]::Transparent)
        $gc.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $gc.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $gc.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $gc.DrawImage($part, [System.Drawing.Rectangle]::new($ox, $oy, $dw, $dh))
        $gc.Dispose()
        [StorybookCutoutBaker]::EnforceTransparentGutter($cellBmp, $GutterPx)

        $dc = $idx % $cols
        $dr = [int][Math]::Floor($idx / $cols)
        $ga.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
        $ga.DrawImage($cellBmp, $dc * $CellSize, $dr * $CellSize, $CellSize, $CellSize)
        $cellBmp.Dispose()
    } finally {
        $part.Dispose()
    }
}

function Stamp-HullWornCell([System.Drawing.Bitmap]$srcSheet, [int]$idx, [double]$fillRatio, [double]$yStretch) {
    $part = [StorybookCutoutBaker]::ExtractMagentaCell($srcSheet, 0, 0, 1, 1, 6)
    try {
        # The rig `hull` socket sits near the companion's paws (footY - hullLift). Place the interior
        # hull floor (~58% down from the top gunwale) on $CANONICAL_RIM.hull (0.35) so the wooden
        # gunwale walls rise up above the socket to cradle the companion's legs/lower body inside the boat.
        $rimPx = $GutterPx + [double]$CANONICAL_RIM.hull * $inner
        $floorFrac = 0.58
        $above = $rimPx - $GutterPx
        $below = ($CellSize - $GutterPx) - $rimPx
        $maxW = $inner * $fillRatio
        $maxH = [Math]::Min($above / $floorFrac, $below / (1.0 - $floorFrac))
        $effH = $part.Height * $yStretch
        $sc = [Math]::Min($maxW / $part.Width, $maxH / $effH)
        $dw = [Math]::Max(1, [int][Math]::Round($part.Width * $sc))
        $dh = [Math]::Max(1, [int][Math]::Round($effH * $sc))
        $ox = [int][Math]::Floor(($CellSize - $dw) / 2.0)
        $oy = [int][Math]::Round($rimPx - ($dh * $floorFrac))

        $cellBmp = [System.Drawing.Bitmap]::new($CellSize, $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $gc = [System.Drawing.Graphics]::FromImage($cellBmp)
        $gc.Clear([System.Drawing.Color]::Transparent)
        $gc.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $gc.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $gc.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $gc.DrawImage($part, [System.Drawing.Rectangle]::new($ox, $oy, $dw, $dh))
        $gc.Dispose()
        [StorybookCutoutBaker]::EnforceTransparentGutter($cellBmp, $GutterPx)

        $dc = $idx % $cols
        $dr = [int][Math]::Floor($idx / $cols)
        $ga.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
        $ga.DrawImage($cellBmp, $dc * $CellSize, $dr * $CellSize, $CellSize, $CellSize)
        $cellBmp.Dispose()
    } finally {
        $part.Dispose()
    }
}

# 1) Declare all baseline sheets + hull/mannequin worn masters and fail fast before touching overlays_storybook.tga if any are missing
$sheetFiles = @(
    @{ file = "overlays_sheet1_master.png"; baseIdx = 0;  count = 16 },
    @{ file = "overlays_sheet2_master.png"; baseIdx = 16; count = 16 },
    @{ file = "overlays_sheet3_master.png"; baseIdx = 32; count = 16 },
    @{ file = "overlays_sheet4_master.png"; baseIdx = 48; count = 15 },
    @{ file = "overlays_sheet5_master.png"; baseIdx = 63; count = 13 }
)
$hullPath = Join-Path $ovDir "lifering_master.png"
$mannequinWorn = @(
    @{ sheet = "cosmetics_m7_master.png"; col = 1; row = 2; idx = 17; fill = 0.88; socket = "eyes";  isSide = $true;  axBias = 0.0;   ayBias = 0.0   }, # wind (Flight Goggles on fly_side)
    @{ sheet = "cosmetics_m7_master.png"; col = 1; row = 1; idx = 19; fill = 0.92; socket = "eyes";  isSide = $true;  axBias = -0.13; ayBias = 0.025 }, # bubbles (Swim Snorkel on fly_side — match wind/explorer_goggles projected lens offset so mask covers eye while tube trails behind temple)
    @{ sheet = "cosmetics_m5_master.png"; col = 0; row = 1; idx = 24; fill = 0.88; socket = "crown"; isSide = $false }, # gear_tank
    @{ sheet = "cosmetics_m5_master.png"; col = 0; row = 2; idx = 25; fill = 0.88; socket = "crown"; isSide = $false }, # gear_healer
    @{ sheet = "cosmetics_m6_master.png"; col = 0; row = 0; idx = 26; fill = 0.90; socket = "crown"; isSide = $false }, # gear_caster
    @{ sheet = "cosmetics_m6_master.png"; col = 0; row = 1; idx = 27; fill = 0.88; socket = "crown"; isSide = $false }, # gear_hunter
    @{ sheet = "cosmetics_m6_master.png"; col = 0; row = 2; idx = 28; fill = 0.86; socket = "crown"; isSide = $false }, # gear_dualwield
    @{ sheet = "cosmetics_m7_master.png"; col = 0; row = 0; idx = 29; fill = 0.88; socket = "crown"; isSide = $false }, # gear_twohand
    @{ sheet = "cosmetics_m1_master.png"; col = 0; row = 1; idx = 50; fill = 0.86; socket = "crown"; isSide = $false }  # holiday_winter_hat
)

foreach ($sf in $sheetFiles) {
    $path = Join-Path $ovDir $sf.file
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $ga.Dispose(); $atlas.Dispose()
        throw "Missing required baseline overlay master sheet: $path"
    }
}
if (-not (Test-Path -LiteralPath $hullPath -PathType Leaf)) {
    $ga.Dispose(); $atlas.Dispose()
    throw "Missing required hull overlay master sheet: $hullPath"
}
foreach ($ov in $mannequinWorn) {
    $p = Join-Path $cosDir $ov.sheet
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
        $ga.Dispose(); $atlas.Dispose()
        throw "Missing required worn overlay master sheet for cell $($ov.idx): $p"
    }
}

$totalPacked = 0
foreach ($sf in $sheetFiles) {
    $path = Join-Path $ovDir $sf.file
    $src = [System.Drawing.Bitmap]::new($path)
    try {
        for ($i = 0; $i -lt $sf.count; $i++) {
            $idx = $sf.baseIdx + $i
            $sc = $i % 4
            $sr = [int][Math]::Floor($i / 4)
            $part = [StorybookCutoutBaker]::ExtractMagentaCell($src, $sc, $sr, 4, 4, 6)
            try {
                Stamp-CenteredOverlayCell $part $idx 0.88
                $totalPacked++
            } finally {
                $part.Dispose()
            }
        }
    } finally {
        $src.Dispose()
    }
}

# 2) Stamp all 10 worn reaction overlays onto their canonical contact rims from eye-level mannequin masters + lifering_master.png
$hullBmp = [System.Drawing.Bitmap]::new($hullPath)
try { Stamp-HullWornCell $hullBmp 18 0.96 1.35 } finally { $hullBmp.Dispose() }

$loadedOv = @{}
try {
    foreach ($ov in $mannequinWorn) {
        $p = Join-Path $cosDir $ov.sheet
        if (-not $loadedOv.ContainsKey($p)) {
            $loadedOv[$p] = [System.Drawing.Bitmap]::new($p)
        }
        $biasX = if ($ov.ContainsKey("axBias")) { [double]$ov.axBias } else { 0.0 }
        $biasY = if ($ov.ContainsKey("ayBias")) { [double]$ov.ayBias } else { 0.0 }
        Stamp-MannequinWornCell $loadedOv[$p] $ov.col $ov.row 3 3 $ov.idx $ov.fill $ov.socket ([bool]$ov.isSide) $biasX $biasY
    }
} finally {
    foreach ($bmp in $loadedOv.Values) { $bmp.Dispose() }
}

$ga.Dispose()

if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($atlas, $cols, $rows, $CellSize, $GutterPx)) {
    $atlas.Dispose()
    throw "Transparent gutter verification failed on overlays_storybook.tga!"
}

[StorybookCutoutBaker]::SaveTgaRle10($atlas, $outPath)
$atlas.Dispose()

$kb = [Math]::Round((Get-Item -LiteralPath $outPath).Length / 1024.0, 1)
Write-Host ("Packed {0} Storybook overlays (10 worn canonical-rim cells) -> {1} ({2} KB, {3}x{4} of {5}px, {6}px transparent gutter)" -f $totalPacked, $outPath, $kb, $cols, $rows, $CellSize, $GutterPx) -ForegroundColor Green
