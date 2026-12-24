<#
.SYNOPSIS
    Generates a strict 0-degree eye-level neutral-gray dummy-head mannequin template (Front,
    Right-Side, Back) on a #FF00FF chroma-key background for painting or generating new
    Storybook wearable cosmetics (#469).
.DESCRIPTION
    Standalone 3D cosmetic renders often introduce 10-26 degree tilts, dark worm's-eye underside
    cavities, far-side back straps cutting across the face, and front lenses showing on back views.
    Painting or generating wearable master sheets directly onto this eye-level neutral-gray
    (#808080) mannequin prevents those defects at source. During atlas baking, run
    `art/process_storybook_cosmetics.ps1 -MannequinKey` to key out the neutral-gray dummy head
    before stamping each view to its canonical contact rim.
.PARAMETER Output
    Destination PNG path (default: addons/Azerotchi/art/cosmetics/mannequin_template.png).
.PARAMETER CellSize
    Width and height of each view cell in pixels (default: 512; 3x1 sheet = 1536x512).
.PARAMETER Rows
    Number of item rows to tile vertically (default: 1).
.PARAMETER ShowGuides
    Optional artist reference overlay showing the crown rim, eye line, and neck line.
    Do NOT pass -ShowGuides when generating an AI/master sheet that will be keyed with -MannequinKey.
.PARAMETER SelfTest
    Verifies template generation and round-trip neutral-gray mannequin keying via
    `StorybookMannequinKeyer::KeyAndTrim`.
.EXAMPLE
    .\addons\Azerotchi\art\make_mannequin_template.ps1
.EXAMPLE
    .\addons\Azerotchi\art\make_mannequin_template.ps1 -SelfTest
#>
[CmdletBinding()]
param(
    [string]$Output,
    [int]$CellSize = 512,
    [int]$Rows = 1,
    [switch]$ShowGuides,
    [switch]$SelfTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

$artDir = $PSScriptRoot
if (-not $Output) {
    $Output = Join-Path (Join-Path $artDir "cosmetics") "mannequin_template.png"
}

function Draw-MannequinCell([System.Drawing.Graphics]$g, [int]$x0, [int]$y0, [int]$sz, [string]$view, [bool]$guides) {
    # Strict neutral gray (#808080, chroma = 0, lum = 128) centered inside StorybookMannequinKeyer's
    # default window (chromaTol <= 14, lum 92..168). No anti-aliasing against #FF00FF so borders
    # stay crisp for chroma-keying.
    $oldSmooth = $g.SmoothingMode
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::None

    $gray = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 128, 128, 128))
    $cx = $x0 + $sz * 0.50
    $headW = $sz * 0.44
    $headH = $sz * 0.42
    $headCy = $y0 + $sz * 0.56
    $neckW = $sz * 0.24
    $neckH = $sz * 0.22
    $neckTop = $headCy + $headH * 0.36

    try {
        # Neck cylinder (eye-level, centered under the head)
        $g.FillRectangle($gray, [float]($cx - $neckW * 0.5), [float]$neckTop, [float]$neckW, [float]$neckH)

        if ($view -eq "side") {
            # Right-facing eye-level head silhouette with subtle brow + muzzle profile
            $g.FillEllipse($gray, [float]($cx - $headW * 0.52), [float]($headCy - $headH * 0.50), [float]$headW, [float]$headH)
            # Subtle right-facing muzzle/beak protrusion at eye/lower-face level
            $snoutW = $sz * 0.14
            $snoutH = $sz * 0.12
            $g.FillEllipse($gray, [float]($cx + $headW * 0.34), [float]($headCy - $snoutH * 0.25), [float]$snoutW, [float]$snoutH)
            # Back-of-head tuft/occiput balance
            $g.FillEllipse($gray, [float]($cx - $headW * 0.56), [float]($headCy - $headH * 0.34), [float]($sz * 0.12), [float]($sz * 0.22))
        } elseif ($view -eq "back") {
            # Symmetric 0-degree back-of-head silhouette
            $g.FillEllipse($gray, [float]($cx - $headW * 0.50), [float]($headCy - $headH * 0.50), [float]$headW, [float]$headH)
            # Subtle side ear-base pads
            $earW = $sz * 0.08
            $earH = $sz * 0.14
            $g.FillEllipse($gray, [float]($cx - $headW * 0.54), [float]($headCy - $earH * 0.50), [float]$earW, [float]$earH)
            $g.FillEllipse($gray, [float]($cx + $headW * 0.54 - $earW), [float]($headCy - $earH * 0.50), [float]$earW, [float]$earH)
        } else {
            # Symmetric 0-degree front silhouette
            $g.FillEllipse($gray, [float]($cx - $headW * 0.50), [float]($headCy - $headH * 0.50), [float]$headW, [float]$headH)
            $earW = $sz * 0.08
            $earH = $sz * 0.14
            $g.FillEllipse($gray, [float]($cx - $headW * 0.54), [float]($headCy - $earH * 0.50), [float]$earW, [float]$earH)
            $g.FillEllipse($gray, [float]($cx + $headW * 0.54 - $earW), [float]($headCy - $earH * 0.50), [float]$earW, [float]$earH)
        }

        if ($guides) {
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $crownY = [float]($headCy - $headH * 0.42)
            $eyeY   = [float]($headCy - $headH * 0.04)
            $neckY  = [float]($neckTop + $neckH * 0.45)

            $penCrown = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(220, 255, 204, 64), 2)
            $penEye   = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(220, 64, 224, 255), 2)
            $penNeck  = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(220, 96, 240, 96), 2)
            $font     = [System.Drawing.Font]::new("Consolas", [float]([Math]::Max(10, $sz * 0.026)), [System.Drawing.FontStyle]::Bold)
            $ink      = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::White)
            try {
                $g.DrawLine($penCrown, [float]($x0 + 16), $crownY, [float]($x0 + $sz - 16), $crownY)
                $g.DrawLine($penEye,   [float]($x0 + 16), $eyeY,   [float]($x0 + $sz - 16), $eyeY)
                $g.DrawLine($penNeck,  [float]($x0 + 16), $neckY,  [float]($x0 + $sz - 16), $neckY)
                $g.DrawString(($view.ToUpperInvariant() + " (0 deg eye-level)"), $font, $ink, [float]($x0 + 12), [float]($y0 + 10))
                $g.DrawString("crown rim", $font, $ink, [float]($x0 + 16), [float]($crownY - 18))
                $g.DrawString("eye line",  $font, $ink, [float]($x0 + 16), [float]($eyeY - 18))
                $g.DrawString("neck line", $font, $ink, [float]($x0 + 16), [float]($neckY - 18))
            } finally {
                $penCrown.Dispose(); $penEye.Dispose(); $penNeck.Dispose(); $font.Dispose(); $ink.Dispose()
            }
        }
    } finally {
        $gray.Dispose()
        $g.SmoothingMode = $oldSmooth
    }
}

function New-MannequinSheet([int]$sz, [int]$rowCount, [bool]$guides) {
    $cols = 3
    $bmp = [System.Drawing.Bitmap]::new($cols * $sz, $rowCount * $sz, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.Clear([System.Drawing.Color]::FromArgb(255, 255, 0, 255)) # #FF00FF chroma key
        $views = @("front", "side", "back")
        for ($r = 0; $r -lt $rowCount; $r++) {
            for ($c = 0; $c -lt $cols; $c++) {
                Draw-MannequinCell $g ($c * $sz) ($r * $sz) $sz $views[$c] $guides
            }
        }
    } finally {
        $g.Dispose()
    }
    return $bmp
}

if ($SelfTest) {
    # Ensure StorybookCutoutBaker and StorybookMannequinKeyer are loaded
    if (-not ("StorybookCutoutBaker" -as [type])) {
        & (Join-Path $artDir "bake_storybook_sheet.ps1") -SelfTest | Out-Null
    }
    if (-not ("StorybookMannequinKeyer" -as [type])) {
        $cosScript = Join-Path $artDir "process_storybook_cosmetics.ps1"
        # Extract and compile StorybookMannequinKeyer without repacking textures
        $raw = Get-Content -LiteralPath $cosScript -Raw
        if ($raw -match "(?s)Add-Type -ReferencedAssemblies @\(`"System\.Drawing`"\) -TypeDefinition @'\r?\n(.*?)\r?\n'@") {
            Add-Type -ReferencedAssemblies @("System.Drawing") -TypeDefinition $Matches[1]
        } else {
            throw "Could not locate StorybookMannequinKeyer definition in process_storybook_cosmetics.ps1"
        }
    }

    $sheet = New-MannequinSheet 256 1 $false
    try {
        # Paint a gold crown over the front mannequin head and verify KeyAndTrim strips the gray head
        $gp = [System.Drawing.Graphics]::FromImage($sheet)
        $gold = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 232, 182, 54))
        $gp.FillRectangle($gold, 80, 48, 96, 44)
        $gold.Dispose(); $gp.Dispose()

        $extracted = [StorybookCutoutBaker]::ExtractMagentaCell($sheet, 0, 0, 3, 1, 4)
        try {
            $keyed = [StorybookMannequinKeyer]::KeyAndTrim($extracted, 14, 92, 168)
            try {
                if ($keyed.Width -lt 90 -or $keyed.Width -gt 102 -or $keyed.Height -lt 40 -or $keyed.Height -gt 48) {
                    throw "Unexpected keyed crown bounds: $($keyed.Width)x$($keyed.Height) (expected ~96x44)"
                }
                $mid = $keyed.GetPixel([int]($keyed.Width / 2), [int]($keyed.Height / 2))
                if ($mid.A -lt 250 -or $mid.R -lt 200) {
                    throw "Expected opaque gold pixel in keyed crown center!"
                }
            } finally {
                $keyed.Dispose()
            }
        } finally {
            $extracted.Dispose()
        }
    } finally {
        $sheet.Dispose()
    }
    Write-Host "PASS: Mannequin template self-test (0-deg Front/Side/Back + StorybookMannequinKeyer round-trip)" -ForegroundColor Green
    exit 0
}

$outAbs = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
$outDir = Split-Path -Parent $outAbs
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}
$bmp = New-MannequinSheet $CellSize $Rows $ShowGuides.IsPresent
try {
    $bmp.Save($outAbs, [System.Drawing.Imaging.ImageFormat]::Png)
} finally {
    $bmp.Dispose()
}
$kb = [Math]::Round((Get-Item -LiteralPath $outAbs).Length / 1024.0, 1)
Write-Host ("Wrote 0-deg eye-level mannequin template -> {0} ({1}x{2}, {3} KB, guides={4})" -f $outAbs, (3 * $CellSize), ($Rows * $CellSize), $kb, $ShowGuides.IsPresent) -ForegroundColor Green
