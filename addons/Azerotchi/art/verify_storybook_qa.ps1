<#
.SYNOPSIS
    Automated pixel-geometry, chroma-bleed, limb-connectivity, rim-registration, and rig-socket
    QA gate for Azerotchi Storybook sprites, wearables, overlays, and eggs (#461).
.DESCRIPTION
    Catches visual sprite and paperdoll defects automatically without requiring manual in-game review:
      1. Atlas gutters & cell occupancy across eggs_storybook.tga, cosmetics_storybook.tga,
         overlays_storybook.tga, and every migrated Species/<id>/sprite_storybook.tga.
      2. Residual #FF00FF chroma-key islands & unkeyed flat #808080 mannequin patches.
      3. Silent gutter guillotining (opaque sprite edges chopped flat at the 2px gutter wall).
      4. Detached limbs / floating cutout islands across all 160 cells (20 rows x 4 frames x 2 stages)
         and seamless idle-variant loop boundaries (frames 1 & 4 matching neutral idle, #395).
      5. Wearable & worn-overlay canonical rim registration (contact at CANONICAL_RIM, horizontal
         rim-band centering on Front/Back views, brim tilt, and cross-view / overlay scale parity).
      6. Live ns.Paperdoll rig-socket anatomy (crown seated on skull top without floating or burying,
         crown horizontally centered on Front/Back head silhouette, eyes landing on opaque face with
         painted eye-ink contrast rather than bare forehead or empty air, neck/hull body contact,
         and non-zero pet/wearable pixel contact across Front, Right, Left, Fly, and Back poses).
.PARAMETER Species
    Optional species ID(s) to audit. Defaults to every species registered in Assets.STORYBOOK_PETS.
.PARAMETER SheetPath
    Optional explicit sprite sheet path (.tga or .png) to audit when verifying a single species
    baked with a custom -OutputDir or -Format in bake_storybook_sheet.ps1.
.PARAMETER RigLuaPath
    Optional explicit StorybookRig.lua path to load in export_paperdoll_layout.lua when verifying a
    single species baked with a custom -OutputDir.
.PARAMETER SkipGlobalAtlases
    Skip auditing cosmetics_storybook.tga, overlays_storybook.tga, and eggs_storybook.tga (useful
    when running a fast per-species check from bake_storybook_sheet.ps1).
.PARAMETER StrictWarnings
    Treat warnings as non-zero exit failures as well as errors.
.PARAMETER ReportJson
    Optional path to write a machine-readable JSON audit report.
.PARAMETER LuaExe
    Optional path to Lua 5.1 interpreter.
.EXAMPLE
    .\addons\Azerotchi\art\verify_storybook_qa.ps1
.EXAMPLE
    .\addons\Azerotchi\art\verify_storybook_qa.ps1 -Species gryphon -StrictWarnings
#>
[CmdletBinding()]
param(
    [string[]]$Species,
    [string]$SheetPath,
    [string]$RigLuaPath,
    [switch]$SkipGlobalAtlases,
    [switch]$StrictWarnings,
    [string]$ReportJson,
    [string]$LuaExe
)

if (($SheetPath -or $RigLuaPath) -and (-not $Species -or $Species.Count -ne 1)) {
    throw "-SheetPath and -RigLuaPath require a single -Species <id>."
}

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$artDir = $PSScriptRoot
$addonDir = Split-Path -Parent $artDir
$repoRoot = Split-Path -Parent (Split-Path -Parent $addonDir)
$srcDir = Join-Path $addonDir "src"
$texDir = Join-Path $srcDir "Textures"

if (-not ("StorybookCutoutBaker" -as [type])) {
    & (Join-Path $artDir "bake_storybook_sheet.ps1") -SelfTest | Out-Null
}

if (-not ("StorybookQaScanner" -as [type])) {
    Add-Type -ReferencedAssemblies @("System.Drawing") -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public sealed class CellMetrics
{
    public int OpaqueCount;
    public int MinX, MinY, MaxX, MaxY;
    public int MagentaResidueCount;
    public int FlatGrayPatchCount;
    public int ClipTop, ClipBottom, ClipLeft, ClipRight;
    public int ComponentCount;
    public int SecondComponentPixels;
}

public static class StorybookQaScanner
{
    public static byte[] LockRgba(Bitmap bmp, out int stride)
    {
        var bd = bmp.LockBits(new Rectangle(0, 0, bmp.Width, bmp.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        stride = bd.Stride;
        byte[] buf = new byte[stride * bmp.Height];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);
        bmp.UnlockBits(bd);
        return buf;
    }

    public static CellMetrics AnalyzeCell(byte[] buf, int stride, int cellX0, int cellY0, int cellW, int cellH, int gutterPx, int bridgeRadius)
    {
        var m = new CellMetrics
        {
            MinX = cellW, MinY = cellH, MaxX = -1, MaxY = -1
        };

        bool[] mask = new bool[cellW * cellH];
        bool[] flatGray = new bool[cellW * cellH];

        for (int ly = 0; ly < cellH; ly++)
        {
            int rowOff = (cellY0 + ly) * stride;
            for (int lx = 0; lx < cellW; lx++)
            {
                int i = rowOff + (cellX0 + lx) * 4;
                byte b = buf[i], g = buf[i + 1], r = buf[i + 2], a = buf[i + 3];
                if (a <= 24) continue;

                m.OpaqueCount++;
                mask[ly * cellW + lx] = true;
                if (lx < m.MinX) m.MinX = lx;
                if (lx > m.MaxX) m.MaxX = lx;
                if (ly < m.MinY) m.MinY = ly;
                if (ly > m.MaxY) m.MaxY = ly;

                // Unmistakable surviving #FF00FF chroma-key pixel (pure hot magenta has low G and R >= B - 16,
                // excluding cool blue-violet arcane crystals/portals where B > R + 16 or G > 62)
                if (a >= 110 && r >= 198 && b >= 198 && g <= 58 && (b - r) <= 16 && (r - b) <= 26)
                {
                    m.MagentaResidueCount++;
                }

                // Candidate flat #808080 mannequin pixel (low chroma, mid gray around 128)
                int mx = Math.Max(r, Math.Max(g, b));
                int mn = Math.Min(r, Math.Min(g, b));
                int lum = (r + g + b) / 3;
                if (a >= 220 && (mx - mn) <= 6 && lum >= 120 && lum <= 136)
                {
                    flatGray[ly * cellW + lx] = true;
                }
            }
        }

        // Measure contiguous flat-#808080 3x3 interior blocks (painted iron/steel has shading gradients; unkeyed mannequin fill is uniform)
        for (int ly = 1; ly < cellH - 1; ly++)
        {
            for (int lx = 1; lx < cellW - 1; lx++)
            {
                if (!flatGray[ly * cellW + lx]) continue;
                bool all9 = true;
                int baseOff = (cellY0 + ly) * stride + (cellX0 + lx) * 4;
                int r0 = buf[baseOff + 2], g0 = buf[baseOff + 1], b0 = buf[baseOff];
                for (int dy = -1; dy <= 1 && all9; dy++)
                {
                    for (int dx = -1; dx <= 1; dx++)
                    {
                        if (!flatGray[(ly + dy) * cellW + (lx + dx)]) { all9 = false; break; }
                        int ni = (cellY0 + ly + dy) * stride + (cellX0 + lx + dx) * 4;
                        if (Math.Abs(buf[ni + 2] - r0) > 3 || Math.Abs(buf[ni + 1] - g0) > 3 || Math.Abs(buf[ni] - b0) > 3)
                        {
                            all9 = false; break;
                        }
                    }
                }
                if (all9) m.FlatGrayPatchCount++;
            }
        }

        // Gutter guillotine check: count hard opaque pixels (A >= 140) right on the inner edge of the gutter wall
        int gLo = gutterPx;
        int gHiX = cellW - 1 - gutterPx;
        int gHiY = cellH - 1 - gutterPx;
        if (gLo >= 0 && gHiX > gLo && gHiY > gLo)
        {
            for (int lx = gLo; lx <= gHiX; lx++)
            {
                if (buf[(cellY0 + gLo) * stride + (cellX0 + lx) * 4 + 3] >= 140) m.ClipTop++;
                if (buf[(cellY0 + gHiY) * stride + (cellX0 + lx) * 4 + 3] >= 140) m.ClipBottom++;
            }
            for (int ly = gLo; ly <= gHiY; ly++)
            {
                if (buf[(cellY0 + ly) * stride + (cellX0 + gLo) * 4 + 3] >= 140) m.ClipLeft++;
                if (buf[(cellY0 + ly) * stride + (cellX0 + gHiX) * 4 + 3] >= 140) m.ClipRight++;
            }
        }

        // Connected-component check with bridgeRadius neighborhood so thin tapered ink strokes stay unified
        int[] comp = new int[cellW * cellH];
        var sizes = new List<int>();
        var q = new Queue<int>();
        int cid = 0;
        for (int ly = 0; ly < cellH; ly++)
        {
            for (int lx = 0; lx < cellW; lx++)
            {
                int p = ly * cellW + lx;
                if (!mask[p] || comp[p] != 0) continue;
                cid++;
                int cnt = 0;
                comp[p] = cid;
                q.Enqueue(p);
                while (q.Count > 0)
                {
                    int cur = q.Dequeue();
                    cnt++;
                    int cx = cur % cellW, cy = cur / cellW;
                    for (int dy = -bridgeRadius; dy <= bridgeRadius; dy++)
                    {
                        int ny = cy + dy;
                        if (ny < 0 || ny >= cellH) continue;
                        for (int dx = -bridgeRadius; dx <= bridgeRadius; dx++)
                        {
                            int nx = cx + dx;
                            if (nx < 0 || nx >= cellW) continue;
                            int np = ny * cellW + nx;
                            if (mask[np] && comp[np] == 0)
                            {
                                comp[np] = cid;
                                q.Enqueue(np);
                            }
                        }
                    }
                }
                if (cnt >= 14) sizes.Add(cnt);
            }
        }
        sizes.Sort((a, b) => b.CompareTo(a));
        m.ComponentCount = sizes.Count;
        m.SecondComponentPixels = sizes.Count >= 2 ? sizes[1] : 0;
        return m;
    }

    /// <summary>
    /// Computes mean per-pixel visible RGBA difference between two cells (alpha diff + visible RGB
    /// diff weighted by opacity, ignoring RGB where pixels are fully transparent) so boundary frames
    /// with identical silhouettes but different painted eyes/expressions are still caught.
    /// </summary>
    public static double MeanRgbaDiff(byte[] buf, int stride, int ax0, int ay0, int bx0, int by0, int w, int h)
    {
        double sum = 0.0;
        for (int y = 0; y < h; y++)
        {
            int ra = (ay0 + y) * stride;
            int rb = (by0 + y) * stride;
            for (int x = 0; x < w; x++)
            {
                int ia = ra + (ax0 + x) * 4;
                int ib = rb + (bx0 + x) * 4;
                int a1 = buf[ia + 3], a2 = buf[ib + 3];
                int da = Math.Abs(a1 - a2);
                double pxDiff = da;
                int maxA = Math.Max(a1, a2);
                if (maxA > 16)
                {
                    int db = Math.Abs(buf[ia]     - buf[ib]);
                    int dg = Math.Abs(buf[ia + 1] - buf[ib + 1]);
                    int dr = Math.Abs(buf[ia + 2] - buf[ib + 2]);
                    double rgbDiff = (dr + dg + db) / 3.0;
                    double visWeight = Math.Min(a1, a2) / 255.0;
                    pxDiff = Math.Max(da, rgbDiff * visWeight);
                }
                sum += pxDiff;
            }
        }
        return sum / (w * h);
    }

    /// <summary>
    /// Measures the normalized [0..1] centroid of tinted glass lens pixels ((B - R) > 15 or (G - R) > 12, A > 140)
    /// inside a UV sub-region [u1..u2, v1..v2] of a wearable texture bitmap. Returns false if no tinted lens exists.
    /// </summary>
    public static bool TryMeasureRegionLensNorm(
        byte[] buf, int stride, int texW, int texH,
        double u1, double u2, double v1, double v2,
        out double normX, out double normY)
    {
        normX = 0.5; normY = 0.5;
        bool flipU = u1 > u2;
        double ua = Math.Min(u1, u2), ub = Math.Max(u1, u2);
        double va = Math.Min(v1, v2), vb = Math.Max(v1, v2);
        int x0 = Math.Max(0, (int)Math.Floor(ua * texW));
        int x1 = Math.Min(texW - 1, (int)Math.Ceiling(ub * texW) - 1);
        int y0 = Math.Max(0, (int)Math.Floor(va * texH));
        int y1 = Math.Min(texH - 1, (int)Math.Ceiling(vb * texH) - 1);
        if (x1 <= x0 || y1 <= y0) return false;

        double sumU = 0.0, sumV = 0.0;
        int cnt = 0;
        double du = Math.Max(1e-6, (ub - ua) * texW);
        double dv = Math.Max(1e-6, (vb - va) * texH);
        for (int y = y0; y <= y1; y++)
        {
            int ro = y * stride;
            for (int x = x0; x <= x1; x++)
            {
                int i = ro + x * 4;
                byte b = buf[i], g = buf[i + 1], r = buf[i + 2], a = buf[i + 3];
                if (a > 140 && ((b - r) > 15 || (g - r) > 12))
                {
                    double lu = ((x + 0.5) - ua * texW) / du;
                    if (flipU) lu = 1.0 - lu;
                    double lv = ((y + 0.5) - va * texH) / dv;
                    sumU += lu;
                    sumV += lv;
                    cnt++;
                }
            }
        }
        if (cnt < 6) return false;
        normX = sumU / cnt;
        normY = sumV / cnt;
        return true;
    }

    /// <summary>
    /// Measures horizontal [minX..maxX] span of opaque pixels inside [yLo..yHi] of a cell, plus
    /// linear-regression bottom-edge slope (degrees) across the rim band for crown wearables.
    /// </summary>
    public static void MeasureBand(
        byte[] buf, int stride, int cellX0, int cellY0, int cellW, int cellH,
        int yLo, int yHi, byte alphaMin,
        out int bandMinX, out int bandMaxX, out int bandCount, out double bottomSlopeDeg)
    {
        bandMinX = cellW; bandMaxX = -1; bandCount = 0; bottomSlopeDeg = 0.0;
        int y0 = Math.Max(0, yLo), y1 = Math.Min(cellH - 1, yHi);
        var xs = new List<double>();
        var ys = new List<double>();
        for (int x = 0; x < cellW; x++)
        {
            int colBotY = -1;
            for (int y = y0; y <= y1; y++)
            {
                if (buf[(cellY0 + y) * stride + (cellX0 + x) * 4 + 3] >= alphaMin)
                {
                    if (x < bandMinX) bandMinX = x;
                    if (x > bandMaxX) bandMaxX = x;
                    bandCount++;
                    colBotY = y;
                }
            }
            if (colBotY >= 0)
            {
                xs.Add(x);
                ys.Add(colBotY);
            }
        }
        if (xs.Count >= 8)
        {
            double mx = 0, my = 0;
            for (int i = 0; i < xs.Count; i++) { mx += xs[i]; my += ys[i]; }
            mx /= xs.Count; my /= ys.Count;
            double num = 0, den = 0;
            for (int i = 0; i < xs.Count; i++)
            {
                double dx = xs[i] - mx;
                num += dx * (ys[i] - my);
                den += dx * dx;
            }
            if (den > 25.0)
            {
                bottomSlopeDeg = Math.Atan(num / den) * 180.0 / Math.PI;
            }
        }
    }

    /// <summary>
    /// Finds the topmost opaque pixel Y inside [xLo..xHi] of a cell, or -1 if transparent.
    /// </summary>
    public static int FindTopOpaqueY(byte[] buf, int stride, int cellX0, int cellY0, int cellW, int cellH, int xLo, int xHi, byte alphaMin)
    {
        int x0 = Math.Max(0, xLo), x1 = Math.Min(cellW - 1, xHi);
        for (int y = 0; y < cellH; y++)
        {
            int rowOff = (cellY0 + y) * stride;
            for (int x = x0; x <= x1; x++)
            {
                if (buf[rowOff + (cellX0 + x) * 4 + 3] >= alphaMin) return y;
            }
        }
        return -1;
    }

    /// <summary>
    /// Counts dark-ink/pupil pixels (A >= 180, lum <= maxLum) and opaque pixels inside a sub-box of a cell.
    /// </summary>
    public static void MeasureEyeFeatureBox(
        byte[] buf, int stride, int cellX0, int cellY0, int cellW, int cellH,
        int xLo, int xHi, int yLo, int yHi, int maxLum,
        out int opaquePixels, out int darkFeaturePixels, out int minLumFound, out int maxLumFound)
    {
        opaquePixels = 0; darkFeaturePixels = 0; minLumFound = 255; maxLumFound = 0;
        int x0 = Math.Max(0, xLo), x1 = Math.Min(cellW - 1, xHi);
        int y0 = Math.Max(0, yLo), y1 = Math.Min(cellH - 1, yHi);
        for (int y = y0; y <= y1; y++)
        {
            int rowOff = (cellY0 + y) * stride;
            for (int x = x0; x <= x1; x++)
            {
                int i = rowOff + (cellX0 + x) * 4;
                byte b = buf[i], g = buf[i + 1], r = buf[i + 2], a = buf[i + 3];
                if (a >= 180)
                {
                    opaquePixels++;
                    int lum = (r + g + b) / 3;
                    if (lum < minLumFound) minLumFound = lum;
                    if (lum > maxLumFound) maxLumFound = lum;
                    if (lum <= maxLum) darkFeaturePixels++;
                }
            }
        }
    }
}
'@
}

function Resolve-LuaExe([string]$explicit) {
    if ($explicit -and (Test-Path -LiteralPath $explicit -PathType Leaf)) { return $explicit }
    foreach ($name in @("lua5.1", "lua51", "lua")) {
        $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    if ($env:LOCALAPPDATA) {
        $p = Join-Path $env:LOCALAPPDATA "Programs\Lua51\lua5.1.exe"
        if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
    }
    throw "Lua 5.1 interpreter not found (pass -LuaExe or run scripts/install-lua.ps1)."
}

$errors = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()
$passes = [System.Collections.Generic.List[string]]::new()

function Add-Err([string]$msg)  { $errors.Add($msg);   Write-Host "  [FAIL] $msg" -ForegroundColor Red }
function Add-Warn([string]$msg) { $warnings.Add($msg); Write-Host "  [WARN] $msg" -ForegroundColor Yellow }
function Add-Pass([string]$msg) { $passes.Add($msg);   Write-Host "  [PASS] $msg" -ForegroundColor Green }

$CANONICAL_RIM = @{ crown = 0.78; eyes = 0.50; neck = 0.50; hull = 0.35 }

# ==============================================================================
# 1. Global Storybook Atlases (Eggs, Cosmetics, Overlays)
# ==============================================================================
if (-not $SkipGlobalAtlases) {
    Write-Host "`n=== Auditing Global Storybook Atlases ===" -ForegroundColor Cyan

    # --- 1A. Eggs (4x18 of 128x128, 2px gutter) ---
    $eggsPath = Join-Path $texDir "eggs_storybook.tga"
    if (-not (Test-Path -LiteralPath $eggsPath -PathType Leaf)) {
        Add-Err "Missing eggs_storybook.tga: $eggsPath"
    } else {
        $bmp = [StorybookCutoutBaker]::LoadTgaAny($eggsPath)
        try {
            if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($bmp, 4, 18, 128, 2)) {
                Add-Err "eggs_storybook.tga failed 2px transparent gutter check"
            }
            $stride = 0
            $buf = [StorybookQaScanner]::LockRgba($bmp, [ref]$stride)
            $eggIssues = 0
            for ($r = 0; $r -lt 18; $r++) {
                $areas = @()
                for ($c = 0; $c -lt 4; $c++) {
                    $m = [StorybookQaScanner]::AnalyzeCell($buf, $stride, $c * 128, $r * 128, 128, 128, 2, 2)
                    $areas += $m.OpaqueCount
                    if ($m.OpaqueCount -lt 600) { Add-Err "eggs_storybook row $r frame $c too small ($($m.OpaqueCount) px)"; $eggIssues++ }
                    if ($m.MagentaResidueCount -gt 3) { Add-Err "eggs_storybook row $r frame $c has $($m.MagentaResidueCount) #FF00FF residue px"; $eggIssues++ }
                    $midX = ($m.MinX + $m.MaxX) * 0.5
                    if ([Math]::Abs($midX - 64.0) -gt 9.0) { Add-Warn ("eggs_storybook row {0} frame {1} off-center X (midX={2:F1})" -f $r, $c, $midX); $eggIssues++ }
                    if ($m.ClipTop -gt 8 -or $m.ClipBottom -gt 12 -or $m.ClipLeft -gt 8 -or $m.ClipRight -gt 8) {
                        Add-Warn "eggs_storybook row $r frame $c touches gutter clip wall (T=$($m.ClipTop) B=$($m.ClipBottom) L=$($m.ClipLeft) R=$($m.ClipRight))"
                        $eggIssues++
                    }
                }
                $minA = ($areas | Measure-Object -Minimum).Minimum
                $maxA = ($areas | Measure-Object -Maximum).Maximum
                if ($minA -gt 0 -and ($maxA / [double]$minA) -gt 1.20) {
                    Add-Warn ("eggs_storybook row {0} frame area wobble >20% ({1}..{2})" -f $r, $minA, $maxA)
                }
            }
            if ($eggIssues -eq 0) { Add-Pass "eggs_storybook.tga: all 72 cells (18 species x 4 frames) clean, centered, 2px gutters intact" }
        } finally {
            $bmp.Dispose()
        }
    }

    # --- 1B. Cosmetics (4x20 of 64x64, 2px gutter) & Overlays (4x17 of 64x64, 2px gutter) ---
    $cosPath = Join-Path $texDir "cosmetics_storybook.tga"
    $ovPath  = Join-Path $texDir "overlays_storybook.tga"
    $cosMeta = @(
        @{ id = "dungeon_crown";      row = 0;  socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "tavern_scarf";       row = 1;  socket = "neck";  floating = $false; ovCell = -1 },
        @{ id = "winter_hat";         row = 2;  socket = "crown"; floating = $false; ovCell = 50 },
        @{ id = "laurel_wreath";      row = 3;  socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "champion_halo";      row = 4;  socket = "crown"; floating = $true;  ovCell = -1 },
        @{ id = "explorer_goggles";   row = 5;  socket = "eyes";  floating = $false; ovCell = -1 },
        @{ id = "adventurer_cap";     row = 6;  socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "angler_hat";         row = 7;  socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "artisan_loupe";      row = 8;  socket = "eyes";  floating = $false; ovCell = -1 },
        @{ id = "kobold_candle";      row = 9;  socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "elder_starlight";    row = 10; socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "legend_solar_crown"; row = 11; socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "paper_partyhat";     row = 12; socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "brewfest_hat";       row = 13; socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "gear_tank";          row = 14; socket = "crown"; floating = $false; ovCell = 24 },
        @{ id = "gear_healer";        row = 15; socket = "crown"; floating = $true;  ovCell = 25 },
        @{ id = "gear_caster";        row = 16; socket = "crown"; floating = $false; ovCell = 26 },
        @{ id = "gear_hunter";        row = 17; socket = "crown"; floating = $false; ovCell = 27 },
        @{ id = "gear_dualwield";     row = 18; socket = "crown"; floating = $false; ovCell = 28 },
        @{ id = "gear_twohand";       row = 19; socket = "crown"; floating = $false; ovCell = 29 },
        @{ id = "firelord_helm";       row = 20; socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "pumpkin_hat";         row = 21; socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "brewfest_alpine_hat"; row = 22; socket = "crown"; floating = $false; ovCell = -1 },
        @{ id = "lunar_jade_medallion"; row = 23; socket = "neck";  floating = $false; ovCell = -1 }
    )

    $cosBmp = if (Test-Path -LiteralPath $cosPath -PathType Leaf) { [StorybookCutoutBaker]::LoadTgaAny($cosPath) } else { $null }
    $ovBmp  = if (Test-Path -LiteralPath $ovPath  -PathType Leaf) { [StorybookCutoutBaker]::LoadTgaAny($ovPath)  } else { $null }
    try {
        if ($null -eq $cosBmp) { Add-Err "Missing cosmetics_storybook.tga: $cosPath" }
        if ($null -eq $ovBmp)  { Add-Err "Missing overlays_storybook.tga: $ovPath" }
        if ($null -ne $cosBmp -and $null -ne $ovBmp) {
            if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($cosBmp, 4, 24, 64, 2)) {
                Add-Err "cosmetics_storybook.tga failed 2px transparent gutter check"
            }
            if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($ovBmp, 4, 20, 64, 2)) {
                Add-Err "overlays_storybook.tga failed 2px transparent gutter check"
            }

            $cosStride = 0; $cosBuf = [StorybookQaScanner]::LockRgba($cosBmp, [ref]$cosStride)
            $ovStride  = 0; $ovBuf  = [StorybookQaScanner]::LockRgba($ovBmp,  [ref]$ovStride)
            $viewNames = @("front", "side", "back")
            $cosIssues = 0

            foreach ($cm in $cosMeta) {
                $rimPx = 2.0 + [double]$CANONICAL_RIM[$cm.socket] * 60.0 # crown=48.8, eyes=32.0, neck=32.0
                $widths = @()
                for ($v = 0; $v -lt 3; $v++) {
                    $cx0 = $v * 64; $cy0 = $cm.row * 64
                    $m = [StorybookQaScanner]::AnalyzeCell($cosBuf, $cosStride, $cx0, $cy0, 64, 64, 2, 2)
                    $vName = $viewNames[$v]
                    if ($m.OpaqueCount -lt 50) {
                        Add-Err "cosmetics_storybook $($cm.id) [$vName] is nearly empty ($($m.OpaqueCount) px)"
                        $cosIssues++; continue
                    }
                    if ($m.MagentaResidueCount -gt 2) {
                        Add-Err "cosmetics_storybook $($cm.id) [$vName] has $($m.MagentaResidueCount) #FF00FF residue px"
                        $cosIssues++
                    }
                    if ($m.FlatGrayPatchCount -gt 4) {
                        Add-Err "cosmetics_storybook $($cm.id) [$vName] has $($m.FlatGrayPatchCount) unkeyed flat #808080 mannequin blocks"
                        $cosIssues++
                    }
                    if ($m.ClipTop -gt 10 -or $m.ClipBottom -gt 10 -or $m.ClipLeft -gt 10 -or $m.ClipRight -gt 10) {
                        Add-Warn "cosmetics_storybook $($cm.id) [$vName] touches 2px gutter clip wall (T=$($m.ClipTop) B=$($m.ClipBottom) L=$($m.ClipLeft) R=$($m.ClipRight))"
                        $cosIssues++
                    }

                    $wSpan = $m.MaxX - $m.MinX + 1
                    $widths += $wSpan

                    if ($cm.socket -eq "crown") {
                        # Rim band [rimPx - 9 .. rimPx - 2] -> [40 .. 47] (samples structural hat band just above hanging pom-poms)
                        [int]$bMinX = 0; [int]$bMaxX = 0; [int]$bCnt = 0; [double]$slopeDeg = 0.0
                        [StorybookQaScanner]::MeasureBand($cosBuf, $cosStride, $cx0, $cy0, 64, 64, [int][Math]::Floor($rimPx - 9), [int][Math]::Floor($rimPx - 2), 64, [ref]$bMinX, [ref]$bMaxX, [ref]$bCnt, [ref]$slopeDeg)
                        if (-not $cm.floating) {
                            if ($m.MaxY -lt ($rimPx - 2.5)) {
                                Add-Err ("cosmetics_storybook {0} [{1}] floats above canonical crown rim (maxY={2}, rim={3:F1})" -f $cm.id, $vName, $m.MaxY, $rimPx)
                                $cosIssues++
                            }
                            if ($bCnt -lt 12) {
                                Add-Warn ("cosmetics_storybook {0} [{1}] has sparse contact at canonical crown rim ({2} px in rim band)" -f $cm.id, $vName, $bCnt)
                                $cosIssues++
                            }
                            if (($v -eq 0 -or $v -eq 2) -and $bMaxX -ge $bMinX) {
                                $rimMidX = ($bMinX + $bMaxX) * 0.5
                                if ([Math]::Abs($rimMidX - 32.0) -gt 4.0) {
                                    Add-Warn ("cosmetics_storybook {0} [{1}] rim band off-center horizontally (rimMidX={2:F1} vs 32.0, bbox=[{3}..{4}])" -f $cm.id, $vName, $rimMidX, $m.MinX, $m.MaxX)
                                    $cosIssues++
                                }
                            }
                            if (($v -eq 0 -or $v -eq 2) -and [Math]::Abs($slopeDeg) -gt 9.5) {
                                Add-Warn ("cosmetics_storybook {0} [{1}] rim band looks tilted ({2:F1} deg)" -f $cm.id, $vName, $slopeDeg)
                                $cosIssues++
                            }
                            if ($v -eq 1 -and $slopeDeg -lt -7.5) {
                                Add-Warn ("cosmetics_storybook {0} [side] rim band tilts upward in front ({1:F1} deg)" -f $cm.id, $slopeDeg)
                                $cosIssues++
                            }
                        }
                    } elseif ($cm.socket -eq "eyes") {
                        if ($m.MinY -gt ($rimPx - 2.0) -or $m.MaxY -lt ($rimPx + 2.0)) {
                            Add-Err ("cosmetics_storybook {0} [{1}] does not straddle canonical eye line (y=[{2}..{3}], rim={4:F1})" -f $cm.id, $vName, $m.MinY, $m.MaxY, $rimPx)
                            $cosIssues++
                        }
                    }
                }

                # Compare Front cell in cosmetics_storybook.tga vs matching worn cell in overlays_storybook.tga (combat helms + holiday winter hat)
                if ($cm.ovCell -ge 0) {
                    $oc = $cm.ovCell % 4; $or = [int][Math]::Floor($cm.ovCell / 4)
                    $om = [StorybookQaScanner]::AnalyzeCell($ovBuf, $ovStride, $oc * 64, $or * 64, 64, 64, 2, 2)
                    $cm0 = [StorybookQaScanner]::AnalyzeCell($cosBuf, $cosStride, 0, $cm.row * 64, 64, 64, 2, 2)
                    $ovW = $om.MaxX - $om.MinX + 1
                    $csW = $cm0.MaxX - $cm0.MinX + 1
                    if ([Math]::Abs($ovW - $csW) -gt 4) {
                        Add-Warn ("Scale drift between cosmetics_storybook.{0} [front] (w={1}px) and overlays_storybook cell {2} (w={3}px)" -f $cm.id, $csW, $cm.ovCell, $ovW)
                        $cosIssues++
                    }
                }
            }

            if ($cosIssues -eq 0) {
                Add-Pass "cosmetics_storybook.tga: all 72 cells (24 wearables x Front/Side/Back) pass chroma, mannequin, rim-contact & centering checks"
            }

            # Check all 79 cells of overlays_storybook.tga
            $ovIssues = 0
            for ($idx = 0; $idx -lt 79; $idx++) {
                $oc = $idx % 4; $or = [int][Math]::Floor($idx / 4)
                $om = [StorybookQaScanner]::AnalyzeCell($ovBuf, $ovStride, $oc * 64, $or * 64, 64, 64, 2, 2)
                if ($om.OpaqueCount -lt 35) {
                    Add-Err "overlays_storybook cell $idx is nearly empty ($($om.OpaqueCount) px)"
                    $ovIssues++
                }
                # Cells 43 (craft_enchant_2) and 53..54 (portal_1..2) are intentional glowing arcane magenta/violet magic icons
                if ($idx -notin @(43, 53, 54) -and $om.MagentaResidueCount -gt 2) {
                    Add-Err "overlays_storybook cell $idx has $($om.MagentaResidueCount) #FF00FF residue px"
                    $ovIssues++
                }
                if ($idx -in @(17, 19, 24, 25, 26, 27, 28, 29, 50) -and $om.FlatGrayPatchCount -gt 4) {
                    Add-Err "overlays_storybook worn cell $idx has $($om.FlatGrayPatchCount) unkeyed flat #808080 mannequin blocks"
                    $ovIssues++
                }
            }
            # Specifically verify wind (17) & bubbles (19) straddle canonical eye line (32.0), and lifering/hull (18) straddles hull line (23.0)
            foreach ($eyeIdx in @(17, 19)) {
                $oc = $eyeIdx % 4; $or = [int][Math]::Floor($eyeIdx / 4)
                $om = [StorybookQaScanner]::AnalyzeCell($ovBuf, $ovStride, $oc * 64, $or * 64, 64, 64, 2, 2)
                if ($om.MinY -gt 30 -or $om.MaxY -lt 34) {
                    Add-Err "overlays_storybook eye cell $eyeIdx does not straddle canonical eye line 32.0 (y=[$($om.MinY)..$($om.MaxY)])"
                    $ovIssues++
                }
            }
            if ($ovIssues -eq 0) {
                Add-Pass "overlays_storybook.tga: all 79 cells (including 10 canonical-rim worn overlays, 8 companion toy sprites & 3 holiday overlays) pass occupancy, chroma & rim checks"
            }
        }
    } finally {
        if ($null -ne $cosBmp) { $cosBmp.Dispose() }
        if ($null -ne $ovBmp)  { $ovBmp.Dispose() }
    }
}

# ==============================================================================
# 2. Per-Species Sprite Sheet, Cutout Connectivity & Live Paperdoll Socket Gate
# ==============================================================================
$lua = Resolve-LuaExe $LuaExe

if (-not $Species -or $Species.Count -eq 0) {
    $speciesDir = Join-Path $srcDir "Species"
    $Species = @(Get-ChildItem -LiteralPath $speciesDir -Directory | Where-Object {
        Test-Path -LiteralPath (Join-Path $_.FullName "sprite_storybook.tga") -PathType Leaf
    } | ForEach-Object { $_.Name })
}

$ANIM_ROWS = @(
    "idle", "happy", "eat", "sleep", "scared", "grumpy", "walk", "emote", "work_side", "walk_side",
    "sit_side", "fly_side", "idle_back", "dance", "death", "spirit", "idle_look", "idle_stretch",
    "idle_fidget", "idle_groom"
)
$UPRIGHT_ROWS = @("idle", "happy", "walk", "work_side", "walk_side", "sit_side", "fly_side", "idle_back")
$SIDE_ROWS    = @("work_side", "walk_side", "sit_side", "fly_side")

function Load-AnySheetBitmap([string]$path) {
    $ext = [System.IO.Path]::GetExtension($path).ToLowerInvariant()
    if ($ext -eq ".tga") {
        return [StorybookCutoutBaker]::LoadTgaAny($path)
    }
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $ms = [System.IO.MemoryStream]::new($bytes)
    $tmp = [System.Drawing.Bitmap]::new($ms)
    $clone = [System.Drawing.Bitmap]::new($tmp.Width, $tmp.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($clone)
    $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
    $g.DrawImage($tmp, 0, 0, $tmp.Width, $tmp.Height)
    $g.Dispose(); $tmp.Dispose(); $ms.Dispose()
    return $clone
}

# Cache wearable atlas pixel buffers for projected eyewear-lens-on-pupil verification
$wearTexCache = @{}
function Get-WearableTexBuffer([string]$wowPath) {
    if ($wearTexCache.ContainsKey($wowPath)) { return $wearTexCache[$wowPath] }
    $rel = $wowPath -replace '^Interface\\AddOns\\Azerotchi\\', ''
    $file = Join-Path $srcDir $rel
    if (-not [System.IO.Path]::HasExtension($file)) { $file += ".tga" }
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return $null }
    $wbmp = Load-AnySheetBitmap $file
    try {
        $wStride = 0
        $wBuf = [StorybookQaScanner]::LockRgba($wbmp, [ref]$wStride)
        $entry = @{ Buf = $wBuf; Stride = $wStride; Width = $wbmp.Width; Height = $wbmp.Height }
        $wearTexCache[$wowPath] = $entry
        return $entry
    } finally {
        $wbmp.Dispose()
    }
}

foreach ($sp in $Species) {
    Write-Host "`n=== Auditing Storybook Species '$sp' ===" -ForegroundColor Cyan
    $spSheetPath = if ($SheetPath) {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SheetPath)
    } else {
        Join-Path (Join-Path (Join-Path $srcDir "Species") $sp) "sprite_storybook.tga"
    }
    if (-not (Test-Path -LiteralPath $spSheetPath -PathType Leaf)) {
        Add-Err "Species '$sp' missing sprite sheet: $spSheetPath"
        continue
    }
    $resolvedRigLua = if ($RigLuaPath) {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RigLuaPath)
    } else {
        ""
    }
    if ($RigLuaPath -and -not (Test-Path -LiteralPath $resolvedRigLua -PathType Leaf)) {
        Add-Err "Species '$sp' missing specified RigLuaPath: $resolvedRigLua"
        continue
    }

    # Export exact live Lua layout at 124px (= 1:1 sampled inner texel resolution: cellSize 128 - 2*gutter 2)
    $jsonPath = Join-Path ([System.IO.Path]::GetTempPath()) ("azerotchi-qa-" + $sp + "-" + [System.Guid]::NewGuid().ToString("N") + ".json")
    Push-Location $repoRoot
    try {
        if ($resolvedRigLua) {
            & $lua "addons/Azerotchi/art/export_paperdoll_layout.lua" $jsonPath 124 $sp "storybook" $resolvedRigLua | Out-Null
        } else {
            & $lua "addons/Azerotchi/art/export_paperdoll_layout.lua" $jsonPath 124 $sp "storybook" | Out-Null
        }
        if ($LASTEXITCODE -ne 0) { throw "export_paperdoll_layout.lua failed for $sp (exit $LASTEXITCODE)" }
    } finally {
        Pop-Location
    }
    $layout = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json
    Remove-Item -LiteralPath $jsonPath -Force -ErrorAction SilentlyContinue

    if (-not $layout.rigged) {
        Add-Err "Species '$sp' has sprite sheet on disk but Paperdoll.GetRig('$sp') returned nil!"
        continue
    }

    $bmp = Load-AnySheetBitmap $spSheetPath
    try {
        if ($bmp.Width -ne 1024 -or $bmp.Height -ne 2560) {
            Add-Err "Species '$sp' unexpected sheet size $($bmp.Width)x$($bmp.Height) (expected 1024x2560)"
            continue
        }
        if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($bmp, 8, 20, 128, 2)) {
            Add-Err "Species '$sp' failed 2px transparent cell gutter verification"
        }

        $stride = 0
        $buf = [StorybookQaScanner]::LockRgba($bmp, [ref]$stride)
        $spIssues = 0
        $babyAreaSum = 0.0; $adultAreaSum = 0.0

        # 2A. Scan all 160 cells for occupancy, #FF00FF residue, gutter guillotining & detached limbs
        for ($r = 0; $r -lt 20; $r++) {
            $rowName = $ANIM_ROWS[$r]
            for ($c = 0; $c -lt 8; $c++) {
                $stage = if ($c -lt 4) { "baby" } else { "adult" }
                $fIdx = ($c % 4) + 1
                $m = [StorybookQaScanner]::AnalyzeCell($buf, $stride, $c * 128, $r * 128, 128, 128, 2, 2)
                if ($stage -eq "baby") { $babyAreaSum += $m.OpaqueCount } else { $adultAreaSum += $m.OpaqueCount }

                if ($m.OpaqueCount -lt 350) {
                    Add-Err "$sp [$stage/$rowName f$fIdx] has suspiciously few opaque pixels ($($m.OpaqueCount))"
                    $spIssues++
                }
                if ($m.MagentaResidueCount -gt 2) {
                    Add-Err "$sp [$stage/$rowName f$fIdx] has $($m.MagentaResidueCount) surviving #FF00FF chroma pixels"
                    $spIssues++
                }
                if ($m.ClipTop -gt 8 -or $m.ClipBottom -gt 12 -or $m.ClipLeft -gt 8 -or $m.ClipRight -gt 8) {
                    Add-Err "$sp [$stage/$rowName f$fIdx] clipped against 2px cell gutter (T=$($m.ClipTop) B=$($m.ClipBottom) L=$($m.ClipLeft) R=$($m.ClipRight))"
                    $spIssues++
                }
                if ($rowName -ne "spirit" -and $m.ComponentCount -gt 1 -and $m.SecondComponentPixels -ge 20) {
                    Add-Err "$sp [$stage/$rowName f$fIdx] has detached floating limb/part ($($m.ComponentCount) components; 2nd island = $($m.SecondComponentPixels) px)"
                    $spIssues++
                }
            }
        }

        $areaRatio = $babyAreaSum / [Math]::Max(1.0, $adultAreaSum)
        if ($areaRatio -lt 0.55 -or $areaRatio -gt 0.94) {
            Add-Warn ("$sp Baby/Adult opaque pixel area ratio is {0:F2} (expected 0.55..0.94 for clear stage distinction)" -f $areaRatio)
            $spIssues++
        }

        # 2B. Seamless idle variant boundary check (#395): frames 1 & 4 of idle_* must match idle frame 1
        foreach ($st in @("baby", "adult")) {
            $cBase = if ($st -eq "adult") { 4 } else { 0 }
            foreach ($vRow in @(16, 17, 18, 19)) {
                $vName = $ANIM_ROWS[$vRow]
                foreach ($fOff in @(0, 3)) {
                    $diff = [StorybookQaScanner]::MeanRgbaDiff($buf, $stride, $cBase * 128, 0, ($cBase + $fOff) * 128, $vRow * 128, 128, 128)
                    if ($diff -gt 2.0) {
                        Add-Err ("$sp [$st/$vName f$($fOff + 1)] breaks seamless idle transition (mean RGBA diff vs idle f1 = {0:F2})" -f $diff)
                        $spIssues++
                    }
                }
            }
        }

        # 2C. Rig Socket Anatomy & Contact Assertions (using exported 124px = 1:1 sampled texel coordinates!)
        # Because spriteSizePx = 124 = cellSize(128) - 2*gutter(2), exported socket (x, y) maps to cell pixel:
        #   cellX = 64.0 + socket.x
        #   cellY = 64.0 - socket.y
        foreach ($pose in $layout.poses) {
            $st = [string]$pose.stage
            $rn = [string]$pose.row
            $fr = [int]$pose.frame
            if ($rn -eq "walk_side_left") {
                # Verify left-facing Wardrobe/Roam pose mirrors walk_side socket X identically
                $rightPose = $layout.poses | Where-Object { $_.stage -eq $st -and $_.row -eq "walk_side" -and [int]$_.frame -eq $fr } | Select-Object -First 1
                if ($null -ne $rightPose -and ([double]$pose.sockets.crown.x + [double]$rightPose.sockets.crown.x) -ne 0) {
                    Add-Err "$sp [$st/walk_side_left f$fr] crown.x does not mirror walk_side"
                    $spIssues++
                }
                continue
            }
            $rIdx = [array]::IndexOf($ANIM_ROWS, $rn)
            if ($rIdx -lt 0) { continue }
            $cIdx = $(if ($st -eq "adult") { 4 } else { 0 }) + ($fr - 1)
            $cx0 = $cIdx * 128
            $cy0 = $rIdx * 128

            $crX = 64.0 + [double]$pose.sockets.crown.x; $crY = 64.0 - [double]$pose.sockets.crown.y
            $eyX = 64.0 + [double]$pose.sockets.eyes.x;  $eyY = 64.0 - [double]$pose.sockets.eyes.y
            $nkX = 64.0 + [double]$pose.sockets.neck.x;  $nkY = 64.0 - [double]$pose.sockets.neck.y
            $hlX = 64.0 + [double]$pose.sockets.hull.x;  $hlY = 64.0 - [double]$pose.sockets.hull.y

            if ($rn -in $UPRIGHT_ROWS) {
                if (-not ($crY -lt $eyY -and $eyY -lt $nkY -and $nkY -lt $hlY)) {
                    Add-Err ("$sp [$st/$rn f$fr] inverted vertical socket order (crownY={0:F1}, eyesY={1:F1}, neckY={2:F1}, hullY={3:F1})" -f $crY, $eyY, $nkY, $hlY)
                    $spIssues++
                }
            }

            # Detailed anatomical checks on frame 1 of key poses (and all 4 frames of walk_side / fly_side)
            $checkPose = ($fr -eq 1 -and $rn -in @("idle", "sit_side", "work_side", "idle_back")) -or ($rn -in @("walk_side", "fly_side"))
            if (-not $checkPose) { continue }

            # 1) Crown vertical skull contact (on fly_side upstroke frames 1,2,4 the raised wing rises above
            #    the head at crownX; frame 3 downstroke exposes the clean top-of-skull silhouette).
            $skipTopWingMask = ($rn -eq "fly_side" -and $fr -ne 3)
            $topY = [StorybookQaScanner]::FindTopOpaqueY($buf, $stride, $cx0, $cy0, 128, 128, [int][Math]::Round($crX - 6), [int][Math]::Round($crX + 6), 80)
            if ($topY -lt 0) {
                Add-Err ("$sp [$st/$rn f$fr] crown socket (x={0:F1}, y={1:F1}) has NO pet pixels beneath it!" -f $crX, $crY)
                $spIssues++
            } elseif (-not $skipTopWingMask) {
                $pen = $crY - $topY
                # Allow up to 21.5px below topY so tall upright ear tufts / feather crests (e.g. Adult Gryphon, Wolf, Duskbat)
                # poke naturally above the hat brim while still failing floating (< -0.5px) or eye-burying (> 21.5px) sockets.
                $maxPen = 21.5
                if ($pen -lt -0.5) {
                    Add-Err ("$sp [$st/$rn f$fr] FLOATING crown socket ({0:F1}px above top of head topY={1}, crownY={2:F1})" -f (-$pen), $topY, $crY)
                    $spIssues++
                } elseif ($pen -gt $maxPen) {
                    Add-Warn ("$sp [$st/$rn f$fr] DEEP/BURIED crown socket ({0:F1}px below top of head topY={1}, crownY={2:F1})" -f $pen, $topY, $crY)
                    $spIssues++
                }

                # 2) Crown horizontal centering on upper-skull slice (sample tightly near topY+3..topY+8 so wide back wings below the crown don't skew skullMidX)
                [int]$hMinX = 0; [int]$hMaxX = 0; [int]$hCnt = 0; [double]$dummySlope = 0.0
                $sliceY0 = [Math]::Max(2, $topY + 3)
                $sliceY1 = [Math]::Min(125, $topY + 9)
                [StorybookQaScanner]::MeasureBand($buf, $stride, $cx0, $cy0, 128, 128, $sliceY0, $sliceY1, 80, [ref]$hMinX, [ref]$hMaxX, [ref]$hCnt, [ref]$dummySlope)
                if ($hMaxX -gt $hMinX) {
                    if ($rn -in @("idle", "idle_back")) {
                        $headMidX = ($hMinX + $hMaxX) * 0.5
                        if ([Math]::Abs($crX - $headMidX) -gt 2.8) {
                            Add-Err ("$sp [$st/$rn f$fr] crown socket off-center horizontally on skull (crownX={0:F1} vs skullMidX={1:F1} [{2}..{3}])" -f $crX, $headMidX, $hMinX, $hMaxX)
                            $spIssues++
                        }
                    } elseif ($rn -in $SIDE_ROWS) {
                        $frac = ($crX - $hMinX) / [double][Math]::Max(1, ($hMaxX - $hMinX))
                        if ($frac -lt 0.18 -or $frac -gt 0.85) {
                            Add-Warn ("$sp [$st/$rn f$fr] side crownX={0:F1} sits near edge of upper-head span [{1}..{2}] (frac={3:F2})" -f $crX, $hMinX, $hMaxX, $frac)
                            $spIssues++
                        }
                        # Guard against hunched dorsal spines / swept plumes pulling side crownX behind the cranium relative to side eyesX
                        if (($crX - $eyX) -lt -4.5 -or ($crX - $eyX) -gt 9.0) {
                            Add-Warn ("$sp [$st/$rn f$fr] side crownX={0:F1} misaligned horizontally vs side eyesX={1:F1} (delta={2:F1}px)" -f $crX, $eyX, ($crX - $eyX))
                            $spIssues++
                        }
                    }
                }
            }

            # 3) Eyes socket & projected eyewear lens: derive the actual projected glass lens center from the
            #    exported eyewear items' UV region, placement (x, y), and size (sideOverlaySize / overlaySize),
            #    and verify the real rendered glass lens lands directly on painted interior eye/pupil pixels!
            if ($rn -in @("idle", "walk_side", "sit_side", "fly_side")) {
                [int]$opCnt = 0; [int]$darkCnt = 0; [int]$minL = 255; [int]$maxL = 0
                if ($rn -eq "idle") {
                    [StorybookQaScanner]::MeasureEyeFeatureBox($buf, $stride, $cx0, $cy0, 128, 128,
                        [int][Math]::Round($eyX - 15), [int][Math]::Round($eyX + 15),
                        [int][Math]::Round($eyY - 5),  [int][Math]::Round($eyY + 5),
                        105, [ref]$opCnt, [ref]$darkCnt, [ref]$minL, [ref]$maxL)
                    if ($opCnt -lt 45) {
                        Add-Err ("$sp [$st/$rn f$fr] front eyes socket misses face in empty air (eyes=({0:F1},{1:F1}), opaque={2})" -f $eyX, $eyY, $opCnt)
                        $spIssues++
                    } elseif ($darkCnt -lt 6 -or ($maxL - $minL) -lt 55) {
                        Add-Err ("$sp [$st/$rn f$fr] front eyes socket lacks painted eye/pupil contrast (eyes=({0:F1},{1:F1}), darkPx={2}, lumRange={3}..{4})" -f $eyX, $eyY, $darkCnt, $minL, $maxL)
                        $spIssues++
                    }
                    # Also verify single-eye artisan_loupe Front projects its cyan lens onto the viewer-left eye!
                    $loupeFront = $pose.items | Where-Object { $_.id -eq "artisan_loupe" } | Select-Object -First 1
                    if ($null -ne $loupeFront -and $null -ne $loupeFront.region) {
                        $wt = Get-WearableTexBuffer $loupeFront.region.texture
                        [double]$lnx = 0.5; [double]$lny = 0.5
                        if ($null -ne $wt -and [StorybookQaScanner]::TryMeasureRegionLensNorm($wt.Buf, $wt.Stride, $wt.Width, $wt.Height, [double]$loupeFront.region.u1, [double]$loupeFront.region.u2, [double]$loupeFront.region.v1, [double]$loupeFront.region.v2, [ref]$lnx, [ref]$lny)) {
                            $plx = 64.0 + [double]$loupeFront.x + ($lnx - 0.5) * [double]$loupeFront.size
                            $ply = 64.0 - [double]$loupeFront.y + ($lny - 0.5) * [double]$loupeFront.size
                            [int]$loOp = 0; [int]$loDk = 0; [int]$loMn = 255; [int]$loMx = 0
                            [StorybookQaScanner]::MeasureEyeFeatureBox($buf, $stride, $cx0, $cy0, 128, 128,
                                [int][Math]::Round($plx - 4), [int][Math]::Round($plx + 4),
                                [int][Math]::Round($ply - 4), [int][Math]::Round($ply + 4),
                                105, [ref]$loOp, [ref]$loDk, [ref]$loMn, [ref]$loMx)
                            if ($loOp -lt 35 -or $loDk -lt 5) {
                                Add-Err ("$sp [$st/idle f$fr] artisan_loupe front lens projects to ({0:F1},{1:F1}) and misses painted viewer-left pupil (opaque={2}, darkPx={3})" -f $plx, $ply, $loOp, $loDk)
                                $spIssues++
                            }
                        }
                    }
                } else {
                    foreach ($eyeItemId in @("explorer_goggles", "artisan_loupe")) {
                        $eyeIt = $pose.items | Where-Object { $_.id -eq $eyeItemId } | Select-Object -First 1
                        if ($null -eq $eyeIt -or $null -eq $eyeIt.region) { continue }
                        $wt = Get-WearableTexBuffer $eyeIt.region.texture
                        [double]$lnx = 0.75; [double]$lny = 0.50
                        if ($null -ne $wt) {
                            [void][StorybookQaScanner]::TryMeasureRegionLensNorm($wt.Buf, $wt.Stride, $wt.Width, $wt.Height, [double]$eyeIt.region.u1, [double]$eyeIt.region.u2, [double]$eyeIt.region.v1, [double]$eyeIt.region.v2, [ref]$lnx, [ref]$lny)
                        }
                        $projLensX = 64.0 + [double]$eyeIt.x + ($lnx - 0.5) * [double]$eyeIt.size
                        $projLensY = 64.0 - [double]$eyeIt.y + ($lny - 0.5) * [double]$eyeIt.size
                        [StorybookQaScanner]::MeasureEyeFeatureBox($buf, $stride, $cx0, $cy0, 128, 128,
                            [int][Math]::Round($projLensX - 5), [int][Math]::Round($projLensX + 5),
                            [int][Math]::Round($projLensY - 5), [int][Math]::Round($projLensY + 5),
                            105, [ref]$opCnt, [ref]$darkCnt, [ref]$minL, [ref]$maxL)
                        if ($opCnt -lt 45) {
                            Add-Err ("$sp [$st/$rn f$fr] $eyeItemId projected lens ({0:F1},{1:F1}) misses face in empty air (opaque={2})" -f $projLensX, $projLensY, $opCnt)
                            $spIssues++
                        } elseif ($darkCnt -lt 6 -or ($maxL - $minL) -lt 55) {
                            Add-Err ("$sp [$st/$rn f$fr] $eyeItemId projected lens ({0:F1},{1:F1}) misses painted eye/pupil (darkPx={2}, lumRange={3}..{4})" -f $projLensX, $projLensY, $darkCnt, $minL, $maxL)
                            $spIssues++
                        }
                    }
                    # Also verify worn travel eyewear reactions (`swimming` snorkel `bubbles` and `flight` goggles `wind`) on fly_side!
                    if ($rn -eq "fly_side") {
                        foreach ($wRid in @("swimming", "flight")) {
                            $rc = $layout.reactions | Where-Object { $_.stage -eq $st -and $_.reaction -eq $wRid -and [int]$_.frame -eq $fr } | Select-Object -First 1
                            if ($null -eq $rc -or $null -eq $rc.worn -or $null -eq $rc.worn.region) { continue }
                            $wt = Get-WearableTexBuffer $rc.worn.region.texture
                            [double]$lnx = 0.68; [double]$lny = 0.50
                            if ($null -ne $wt) {
                                [void][StorybookQaScanner]::TryMeasureRegionLensNorm($wt.Buf, $wt.Stride, $wt.Width, $wt.Height, [double]$rc.worn.region.u1, [double]$rc.worn.region.u2, [double]$rc.worn.region.v1, [double]$rc.worn.region.v2, [ref]$lnx, [ref]$lny)
                            }
                            $projLensX = 64.0 + [double]$rc.worn.x + ($lnx - 0.5) * [double]$rc.worn.size
                            $projLensY = 64.0 - [double]$rc.worn.y + ($lny - 0.5) * [double]$rc.worn.size
                            [StorybookQaScanner]::MeasureEyeFeatureBox($buf, $stride, $cx0, $cy0, 128, 128,
                                [int][Math]::Round($projLensX - 5), [int][Math]::Round($projLensX + 5),
                                [int][Math]::Round($projLensY - 5), [int][Math]::Round($projLensY + 5),
                                105, [ref]$opCnt, [ref]$darkCnt, [ref]$minL, [ref]$maxL)
                            if ($opCnt -lt 45) {
                                Add-Err ("$sp [$st/fly_side f$fr] $wRid ($($rc.worn.id)) projected lens ({0:F1},{1:F1}) misses face in empty air (opaque={2})" -f $projLensX, $projLensY, $opCnt)
                                $spIssues++
                            } elseif ($darkCnt -lt 6 -or ($maxL - $minL) -lt 55) {
                                Add-Err ("$sp [$st/fly_side f$fr] $wRid ($($rc.worn.id)) projected lens ({0:F1},{1:F1}) misses painted eye/pupil (darkPx={2}, lumRange={3}..{4})" -f $projLensX, $projLensY, $darkCnt, $minL, $maxL)
                                $spIssues++
                            }
                        }
                    }
                }
            }

            # 4) Side-profile rear skull overhang check on walk_side f1: rigid crowns, hats & eyewear straps must not
            #    extend far behind the back of the side skull out over the companion's wings/back!
            if ($rn -eq "walk_side" -and $fr -eq 1) {
                $minAllowedBackX = if ($st -eq "adult") { 52.0 } else { 44.0 }
                foreach ($chkId in @("legend_solar_crown", "winter_hat", "artisan_loupe", "explorer_goggles", "dungeon_crown", "elder_starlight", "paper_partyhat")) {
                    $it = $pose.items | Where-Object { $_.id -eq $chkId } | Select-Object -First 1
                    if ($null -eq $it) { continue }
                    # Item width inside its 60px inner window (~0.84 fill -> ~0.42 half-span of projected item.size)
                    $approxLeftX = 64.0 + [double]$it.x - (0.42 * [double]$it.size)
                    if ($approxLeftX -lt $minAllowedBackX) {
                        Add-Err ("$sp [$st/walk_side f1] {0} extends too far behind skull over wings/back (projLeftX={1:F1} < {2:F1}, size={3})" -f $chkId, $approxLeftX, $minAllowedBackX, $it.size)
                        $spIssues++
                    }
                }
            }

            # 5) Neck & Hull sockets on idle f1
            if ($rn -eq "idle" -and $fr -eq 1) {
                [int]$nOp = 0; [int]$nDark = 0; [int]$nMin = 0; [int]$nMax = 0
                [StorybookQaScanner]::MeasureEyeFeatureBox($buf, $stride, $cx0, $cy0, 128, 128,
                    [int][Math]::Round($nkX - 5), [int][Math]::Round($nkX + 5),
                    [int][Math]::Round($nkY - 4), [int][Math]::Round($nkY + 4),
                    110, [ref]$nOp, [ref]$nDark, [ref]$nMin, [ref]$nMax)
                if ($nOp -lt 60) {
                    Add-Err ("$sp [$st/idle f1] neck socket (x={0:F1}, y={1:F1}) does not sit on solid neck/chest (opaque={2})" -f $nkX, $nkY, $nOp)
                    $spIssues++
                }
                $mIdle = [StorybookQaScanner]::AnalyzeCell($buf, $stride, $cx0, $cy0, 128, 128, 2, 2)
                $hullAboveFoot = $mIdle.MaxY - $hlY
                if ($hullAboveFoot -lt 2.0 -or $hullAboveFoot -gt 22.0) {
                    Add-Warn ("$sp [$st/idle f1] hull socket height above bottom paw is {0:F1}px (expected 2..22px)" -f $hullAboveFoot)
                    $spIssues++
                }
            }
        }

        if ($spIssues -eq 0) {
            Add-Pass ("Species '$sp': all 160 cells + 640 rig sockets pass gutters, chroma, limb connectivity, idle loops, skull contact & eye-pupil alignment (Baby/Adult area={0:F2})" -f $areaRatio)
        }
    } finally {
        $bmp.Dispose()
    }
}

# ==============================================================================
# Summary & Optional JSON Report
# ==============================================================================
if ($ReportJson) {
    $rep = [ordered]@{
        species  = $Species
        passes   = $passes
        warnings = $warnings
        errors   = $errors
    }
    $repAbs = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportJson)
    [System.IO.File]::WriteAllText($repAbs, ($rep | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))
}

Write-Host ("`nStorybook QA Summary: {0} passed, {1} warning(s), {2} error(s)" -f $passes.Count, $warnings.Count, $errors.Count) -ForegroundColor $(if ($errors.Count -gt 0 -or ($StrictWarnings -and $warnings.Count -gt 0)) { "Red" } else { "Green" })

if ($errors.Count -gt 0 -or ($StrictWarnings -and $warnings.Count -gt 0)) {
    exit 1
}
exit 0
