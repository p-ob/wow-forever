<#
.SYNOPSIS
    Renders Azerotchi paperdoll QA sheets (and optional animated GIFs) from the live addon Lua (#469).
.DESCRIPTION
    Runs art/export_paperdoll_layout.lua under Lua 5.1, which loads the real addon code and dumps
    every wearable placement exactly as ns.Paperdoll / ns.Animator compute it in-game, projected to
    -SpriteSize. This script contains ZERO placement math: it only blits the sprite and wearable
    texture regions at the exported coordinates, so QA sheets can never disagree with live poses.

    Output sheet:
      * Pose matrix: every animation row (rows) x stage x wearable (columns) for the chosen frames,
        optionally with the baked rig sockets drawn as markers (-ShowSockets).
      * Worn reaction gear (swim snorkel, flight goggles, rowboat hull, combat helms) on the exact
        animation row and motion offset the live Animator uses.
.PARAMETER Output
    Destination PNG path for the QA sheet.
.PARAMETER GifOutput
    Optional destination for an animated GIF cycling frames 1-4 of -GifRows.
.PARAMETER Species
    Species id to render (default gryphon).
.PARAMETER SpriteSize
    Rendered sprite size in px; every surface size (38 / 56 / 64 / 96) is valid (default 96).
.PARAMETER Frames
    Frame indices for the static pose matrix (default 1).
.PARAMETER Rows
    Optional subset of animation rows for the static pose matrix (default: all 20).
.PARAMETER GifRows
    Animation rows shown side by side in the GIF (default idle, walk_side, sit_side, sleep, idle_back, dance).
.PARAMETER ShowSockets
    Draws the rig sockets (crown = gold, eyes = cyan, neck = magenta, hull = green) on each cell.
.PARAMETER LuaExe
    Lua 5.1 interpreter (default: lua5.1 on PATH or %LOCALAPPDATA%\Programs\Lua51\lua5.1.exe).
.EXAMPLE
    .\addons\Azerotchi\art\render_paperdoll_qa.ps1 -Output .\paperdoll_qa.png -ShowSockets -GifOutput .\paperdoll_qa.gif
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Output,
    [string]$GifOutput,
    [string]$Species = "gryphon",
    [int]$SpriteSize = 96,
    [int[]]$Frames = @(1),
    [string[]]$Rows,
    [string[]]$GifRows = @("idle", "walk_side", "sit_side", "sleep", "idle_back", "dance"),
    [switch]$ShowSockets,
    [string]$LuaExe
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$artDir = $PSScriptRoot
$addonDir = Split-Path -Parent $artDir
$repoRoot = Split-Path -Parent (Split-Path -Parent $addonDir)
$srcDir = Join-Path $addonDir "src"

# Reuse StorybookCutoutBaker's TGA decoder
if (-not ("StorybookCutoutBaker" -as [type])) {
    & (Join-Path $artDir "bake_storybook_sheet.ps1") -SelfTest | Out-Null
}

if (-not ("PaperdollGifWriter" -as [type])) {
    Add-Type -ReferencedAssemblies @("System.Drawing") -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

/// <summary>Looping animated GIF writer with a shared median-cut 256-color palette.</summary>
public static class PaperdollGifWriter
{
    private static int[] ReadPixels(Bitmap bmp)
    {
        var bd = bmp.LockBits(new Rectangle(0, 0, bmp.Width, bmp.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        int[] px = new int[bmp.Width * bmp.Height];
        for (int y = 0; y < bmp.Height; y++)
            Marshal.Copy(bd.Scan0 + y * bd.Stride, px, y * bmp.Width, bmp.Width);
        bmp.UnlockBits(bd);
        return px;
    }

    private static List<int[]> MedianCut(List<int> colors, int maxColors)
    {
        var boxes = new List<List<int>> { colors };
        while (boxes.Count < maxColors)
        {
            int best = -1, bestRange = -1, bestCh = 0;
            for (int b = 0; b < boxes.Count; b++)
            {
                if (boxes[b].Count < 2) continue;
                for (int ch = 0; ch < 3; ch++)
                {
                    int mn = 255, mx = 0, sh = 16 - ch * 8;
                    foreach (int c in boxes[b]) { int v = (c >> sh) & 255; if (v < mn) mn = v; if (v > mx) mx = v; }
                    if (mx - mn > bestRange) { bestRange = mx - mn; best = b; bestCh = ch; }
                }
            }
            if (best < 0 || bestRange <= 0) break;
            int shift = 16 - bestCh * 8;
            var box = boxes[best];
            box.Sort((a, c) => ((a >> shift) & 255).CompareTo((c >> shift) & 255));
            int mid = box.Count / 2;
            boxes[best] = box.GetRange(0, mid);
            boxes.Add(box.GetRange(mid, box.Count - mid));
        }
        var pal = new List<int[]>();
        foreach (var box in boxes)
        {
            long r = 0, g = 0, b = 0;
            foreach (int c in box) { r += (c >> 16) & 255; g += (c >> 8) & 255; b += c & 255; }
            int n = Math.Max(1, box.Count);
            pal.Add(new[] { (int)(r / n), (int)(g / n), (int)(b / n) });
        }
        while (pal.Count < 256) pal.Add(new[] { 0, 0, 0 });
        return pal;
    }

    private static void WriteLzw(BinaryWriter w, byte[] idx, int minCodeSize)
    {
        w.Write((byte)minCodeSize);
        int clear = 1 << minCodeSize, eoi = clear + 1, codeSize = minCodeSize + 1, next = eoi + 1;
        var dict = new Dictionary<int, int>();
        var sub = new List<byte>();
        int bitBuf = 0, bitCnt = 0;
        Action<int> emit = code =>
        {
            bitBuf |= code << bitCnt;
            bitCnt += codeSize;
            while (bitCnt >= 8) { sub.Add((byte)(bitBuf & 255)); bitBuf >>= 8; bitCnt -= 8; }
        };
        emit(clear);
        int prefix = idx[0];
        for (int i = 1; i < idx.Length; i++)
        {
            int k = idx[i];
            int key = (prefix << 8) | k;
            int found;
            if (dict.TryGetValue(key, out found)) { prefix = found; continue; }
            emit(prefix);
            if (next < 4096)
            {
                dict[key] = next++;
                if (next > (1 << codeSize) && codeSize < 12) codeSize++;
            }
            else
            {
                emit(clear);
                dict.Clear();
                codeSize = minCodeSize + 1;
                next = eoi + 1;
            }
            prefix = k;
        }
        emit(prefix);
        emit(eoi);
        if (bitCnt > 0) sub.Add((byte)(bitBuf & 255));
        for (int i = 0; i < sub.Count; i += 255)
        {
            int n = Math.Min(255, sub.Count - i);
            w.Write((byte)n);
            for (int j = 0; j < n; j++) w.Write(sub[i + j]);
        }
        w.Write((byte)0);
    }

    public static void Write(string path, Bitmap[] frames, int delayCs)
    {
        int w = frames[0].Width, h = frames[0].Height;
        var all = new List<int[]>();
        var samples = new List<int>();
        foreach (var f in frames)
        {
            int[] px = ReadPixels(f);
            all.Add(px);
            for (int i = 0; i < px.Length; i += 3) samples.Add(px[i] & 0xFFFFFF);
        }
        var pal = MedianCut(samples, 256);
        var cache = new Dictionary<int, byte>();
        using (var fs = new FileStream(path, FileMode.Create, FileAccess.Write))
        using (var bw = new BinaryWriter(fs))
        {
            bw.Write(new[] { (byte)'G', (byte)'I', (byte)'F', (byte)'8', (byte)'9', (byte)'a' });
            bw.Write((ushort)w); bw.Write((ushort)h);
            bw.Write((byte)0xF7); bw.Write((byte)0); bw.Write((byte)0);
            foreach (var c in pal) { bw.Write((byte)c[0]); bw.Write((byte)c[1]); bw.Write((byte)c[2]); }
            bw.Write(new byte[] { 0x21, 0xFF, 11 });
            bw.Write(System.Text.Encoding.ASCII.GetBytes("NETSCAPE2.0"));
            bw.Write(new byte[] { 3, 1, 0, 0, 0 });
            foreach (int[] px in all)
            {
                bw.Write(new byte[] { 0x21, 0xF9, 4, 0 });
                bw.Write((ushort)delayCs);
                bw.Write(new byte[] { 0, 0 });
                bw.Write((byte)0x2C);
                bw.Write((ushort)0); bw.Write((ushort)0); bw.Write((ushort)w); bw.Write((ushort)h);
                bw.Write((byte)0);
                byte[] idx = new byte[px.Length];
                for (int i = 0; i < px.Length; i++)
                {
                    int c = px[i] & 0xFFFFFF;
                    byte pi;
                    if (!cache.TryGetValue(c, out pi))
                    {
                        int r = (c >> 16) & 255, g = (c >> 8) & 255, b = c & 255, bestD = int.MaxValue;
                        for (int p = 0; p < 256; p++)
                        {
                            int dr = r - pal[p][0], dg = g - pal[p][1], db = b - pal[p][2];
                            int d = dr * dr * 3 + dg * dg * 4 + db * db * 2;
                            if (d < bestD) { bestD = d; pi = (byte)p; }
                        }
                        cache[c] = pi;
                    }
                    idx[i] = pi;
                }
                WriteLzw(bw, idx, 8);
            }
            bw.Write((byte)0x3B);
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

# ---------------------------------------------------------------------------
# 1) Export live layout from the addon's own Lua
# ---------------------------------------------------------------------------
$lua = Resolve-LuaExe $LuaExe
$jsonPath = Join-Path ([System.IO.Path]::GetTempPath()) ("azerotchi-paperdoll-" + [System.Guid]::NewGuid().ToString("N") + ".json")
Push-Location $repoRoot
try {
    & $lua "addons/Azerotchi/art/export_paperdoll_layout.lua" $jsonPath $SpriteSize $Species "storybook" | Write-Host
    if ($LASTEXITCODE -ne 0) { throw "Paperdoll layout export failed (exit $LASTEXITCODE)" }
} finally {
    Pop-Location
}
$layout = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json
Remove-Item -LiteralPath $jsonPath -Force -ErrorAction SilentlyContinue

# ---------------------------------------------------------------------------
# 2) Texture cache (Interface\AddOns\Azerotchi\... -> src\...)
# ---------------------------------------------------------------------------
$texCache = @{}
function Get-Texture([string]$wowPath) {
    if ($texCache.ContainsKey($wowPath)) { return $texCache[$wowPath] }
    $rel = $wowPath -replace '^Interface\\AddOns\\Azerotchi\\', ''
    $file = Join-Path $srcDir $rel
    if (-not [System.IO.Path]::HasExtension($file)) { $file += ".tga" }
    $bmp = [StorybookCutoutBaker]::LoadTgaAny($file)
    $texCache[$wowPath] = $bmp
    return $bmp
}

function Draw-Region($g, $region, [double]$cx, [double]$cy, [double]$size) {
    if ($null -eq $region -or $size -le 0) { return }
    $bmp = Get-Texture $region.texture
    $u1 = [double]$region.u1; $u2 = [double]$region.u2
    $v1 = [double]$region.v1; $v2 = [double]$region.v2
    $flip = $u1 -gt $u2
    $ua = [Math]::Min($u1, $u2); $ub = [Math]::Max($u1, $u2)
    $src = [System.Drawing.RectangleF]::new([float]($ua * $bmp.Width), [float]($v1 * $bmp.Height), [float](($ub - $ua) * $bmp.Width), [float](($v2 - $v1) * $bmp.Height))
    $g.InterpolationMode = if ($region.filter -eq "NEAREST") { [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor } else { [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic }
    $half = $size / 2.0
    if ($flip) {
        $pts = [System.Drawing.PointF[]]@(
            [System.Drawing.PointF]::new([float]($cx + $half), [float]($cy - $half)),
            [System.Drawing.PointF]::new([float]($cx - $half), [float]($cy - $half)),
            [System.Drawing.PointF]::new([float]($cx + $half), [float]($cy + $half))
        )
    } else {
        $pts = [System.Drawing.PointF[]]@(
            [System.Drawing.PointF]::new([float]($cx - $half), [float]($cy - $half)),
            [System.Drawing.PointF]::new([float]($cx + $half), [float]($cy - $half)),
            [System.Drawing.PointF]::new([float]($cx - $half), [float]($cy + $half))
        )
    }
    $g.DrawImage($bmp, $pts, $src, [System.Drawing.GraphicsUnit]::Pixel)
}

$socketColors = @{
    crown = [System.Drawing.Color]::FromArgb(255, 255, 204, 64)
    eyes  = [System.Drawing.Color]::FromArgb(255, 64, 224, 255)
    neck  = [System.Drawing.Color]::FromArgb(255, 255, 72, 200)
    hull  = [System.Drawing.Color]::FromArgb(255, 96, 240, 96)
}
$cellPx = [int]([Math]::Ceiling($SpriteSize * 1.35))
$labelW = 112
$headerH = 44
$bgCell = [System.Drawing.Color]::FromArgb(255, 44, 40, 52)
$bgCellAlt = [System.Drawing.Color]::FromArgb(255, 52, 47, 61)
$fontSmall = [System.Drawing.Font]::new("Consolas", [float]9, [System.Drawing.FontStyle]::Bold)
$fontTitle = [System.Drawing.Font]::new("Segoe UI", [float]11, [System.Drawing.FontStyle]::Bold)
$ink = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 238, 214, 148))
$dim = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 160, 150, 170))

$items = @($layout.poses[0].items | ForEach-Object { $_.id })
$allRows = @($layout.poses | ForEach-Object { $_.row } | Select-Object -Unique)
$rowList = if ($Rows) { @($allRows | Where-Object { $Rows -contains $_ }) } else { $allRows }

function Draw-PoseCell($g, $pose, $item, [int]$x0, [int]$y0, [bool]$alt) {
    $bg = [System.Drawing.SolidBrush]::new($(if ($alt) { $bgCellAlt } else { $bgCell }))
    $g.FillRectangle($bg, $x0, $y0, $cellPx, $cellPx)
    $bg.Dispose()
    $cx = $x0 + $cellPx / 2.0
    $cy = $y0 + $cellPx / 2.0
    Draw-Region $g $pose.pet $cx $cy $SpriteSize
    if ($null -ne $item) {
        # Exported coordinates are Y-up relative to the sprite center (WoW SetPoint CENTER offsets)
        Draw-Region $g $item.region ($cx + [double]$item.x) ($cy - [double]$item.y) ([double]$item.size)
    }
    if ($ShowSockets -and $null -ne $pose.sockets) {
        foreach ($sid in @("crown", "eyes", "neck", "hull")) {
            $s = $pose.sockets.PSObject.Properties[$sid]
            if ($null -eq $s) { continue }
            $mx = [float]($cx + [double]$s.Value.x); $my = [float]($cy - [double]$s.Value.y)
            $br = [System.Drawing.SolidBrush]::new($socketColors[$sid])
            $g.FillEllipse($br, $mx - 2.5, $my - 2.5, 5, 5)
            $br.Dispose()
        }
    }
}

function Find-Pose([string]$stage, [string]$row, [int]$frame) {
    foreach ($p in $layout.poses) {
        if ($p.stage -eq $stage -and $p.row -eq $row -and [int]$p.frame -eq $frame) { return $p }
    }
    return $null
}

# ---------------------------------------------------------------------------
# 3) Static QA sheet: pose matrix + worn reaction gear
# ---------------------------------------------------------------------------
$colSpecs = @()
foreach ($stage in @("baby", "adult")) {
    foreach ($itemId in $items) {
        foreach ($f in $Frames) { $colSpecs += ,@($stage, $itemId, $f) }
    }
}
$reactionIds = @($layout.reactions | ForEach-Object { $_.reaction } | Select-Object -Unique)
$sheetW = $labelW + $colSpecs.Count * $cellPx
$reactCols = $reactionIds.Count
$reactW = $labelW + $reactCols * $cellPx
$sheetW = [Math]::Max($sheetW, $reactW)
$poseH = $headerH + $rowList.Count * $cellPx
$reactH = $headerH + 2 * $cellPx
$sheetH = $poseH + 12 + $reactH

$sheet = [System.Drawing.Bitmap]::new($sheetW, $sheetH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($sheet)
$g.Clear([System.Drawing.Color]::FromArgb(255, 24, 22, 30))
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

$g.DrawString(("Paperdoll QA - {0} ({1}) @ {2}px - frames {3}" -f $layout.species, $layout.artStyle, $layout.spriteSizePx, ($Frames -join ",")), $fontTitle, $ink, [float]6, [float]2)
for ($c = 0; $c -lt $colSpecs.Count; $c++) {
    $spec = $colSpecs[$c]
    $label = if ($Frames.Count -gt 1) { "{0} (f{2})`n{1}" -f $spec[0], $spec[1], $spec[2] } else { "{0}`n{1}" -f $spec[0], $spec[1] }
    $g.DrawString($label, $fontSmall, $dim, [float]($labelW + $c * $cellPx + 4), [float]19)
}
for ($r = 0; $r -lt $rowList.Count; $r++) {
    $row = $rowList[$r]
    $y0 = $headerH + $r * $cellPx
    $g.DrawString($row, $fontSmall, $ink, [float]6, [float]($y0 + $cellPx / 2 - 6))
    for ($c = 0; $c -lt $colSpecs.Count; $c++) {
        $spec = $colSpecs[$c]
        $pose = Find-Pose $spec[0] $row $spec[2]
        if ($null -eq $pose) { continue }
        $item = $pose.items | Where-Object { $_.id -eq $spec[1] } | Select-Object -First 1
        Draw-PoseCell $g $pose $item ($labelW + $c * $cellPx) $y0 ((($r + $c) % 2) -eq 1)
    }
}

$ry = $poseH + 12
$g.DrawString("Worn reaction gear (live Animator snapshot: row, motion offset, worn overlay)", $fontTitle, $ink, [float]6, [float]$ry)
for ($c = 0; $c -lt $reactCols; $c++) {
    $g.DrawString($reactionIds[$c].Replace("_", "`n"), $fontSmall, $dim, [float]($labelW + $c * $cellPx + 4), [float]($ry + 19))
}
$stages = @("baby", "adult")
for ($s = 0; $s -lt 2; $s++) {
    $y0 = $ry + $headerH + $s * $cellPx
    $g.DrawString($stages[$s], $fontSmall, $ink, [float]6, [float]($y0 + $cellPx / 2 - 6))
    for ($c = 0; $c -lt $reactCols; $c++) {
        $cell = $layout.reactions | Where-Object { $_.stage -eq $stages[$s] -and $_.reaction -eq $reactionIds[$c] -and [int]$_.frame -eq 1 } | Select-Object -First 1
        if ($null -eq $cell) {
            $cell = $layout.reactions | Where-Object { $_.stage -eq $stages[$s] -and $_.reaction -eq $reactionIds[$c] } | Select-Object -First 1
        }
        if ($null -eq $cell) { continue }
        $x0 = $labelW + $c * $cellPx
        $bg = [System.Drawing.SolidBrush]::new($(if ((($s + $c) % 2) -eq 1) { $bgCellAlt } else { $bgCell }))
        $g.FillRectangle($bg, $x0, $y0, $cellPx, $cellPx)
        $bg.Dispose()
        $cx = $x0 + $cellPx / 2.0
        $cy = $y0 + $cellPx / 2.0
        # Pet motion offsets are screen px, exactly as ApplyToTextures adds them live
        $px = $cx + [double]$cell.offsetX
        $py = $cy - [double]$cell.offsetY
        Draw-Region $g $cell.pet $px $py $SpriteSize
        if ($null -ne $cell.worn) {
            Draw-Region $g $cell.worn.region ($px + [double]$cell.worn.x) ($py - [double]$cell.worn.y) ([double]$cell.worn.size)
        }
    }
}
$g.Dispose()
$outAbs = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
$outDir = Split-Path -Parent $outAbs
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
$sheet.Save($outAbs, [System.Drawing.Imaging.ImageFormat]::Png)
$sheet.Dispose()
Write-Host "Paperdoll QA sheet -> $outAbs" -ForegroundColor Green

# ---------------------------------------------------------------------------
# 4) Optional animated GIF: frames 1-4 of -GifRows for every stage x wearable
# ---------------------------------------------------------------------------
if ($GifOutput) {
    $gifRowsUsed = @($GifRows | Where-Object { $allRows -contains $_ })
    $gifCols = $gifRowsUsed.Count
    $gifLines = @()
    foreach ($stage in @("baby", "adult")) { foreach ($itemId in $items) { $gifLines += ,@($stage, $itemId) } }
    $gw = $labelW + $gifCols * $cellPx
    $gh = $headerH + $gifLines.Count * $cellPx
    $gifFrames = @()
    for ($f = 1; $f -le 4; $f++) {
        $fb = [System.Drawing.Bitmap]::new($gw, $gh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $gg = [System.Drawing.Graphics]::FromImage($fb)
        $gg.Clear([System.Drawing.Color]::FromArgb(255, 24, 22, 30))
        $gg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $gg.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $gg.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        for ($c = 0; $c -lt $gifCols; $c++) {
            $gg.DrawString($gifRowsUsed[$c], $fontSmall, $dim, [float]($labelW + $c * $cellPx + 3), [float]14)
        }
        for ($l = 0; $l -lt $gifLines.Count; $l++) {
            $line = $gifLines[$l]
            $y0 = $headerH + $l * $cellPx
            $gg.DrawString(("{0}`n{1}" -f $line[0], $line[1]), $fontSmall, $ink, [float]6, [float]($y0 + $cellPx / 2 - 12))
            for ($c = 0; $c -lt $gifCols; $c++) {
                $pose = Find-Pose $line[0] $gifRowsUsed[$c] $f
                if ($null -eq $pose) { continue }
                $item = $pose.items | Where-Object { $_.id -eq $line[1] } | Select-Object -First 1
                Draw-PoseCell $gg $pose $item ($labelW + $c * $cellPx) $y0 ((($l + $c) % 2) -eq 1)
            }
        }
        $gg.Dispose()
        $gifFrames += $fb
    }
    $gifAbs = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($GifOutput)
    [PaperdollGifWriter]::Write($gifAbs, [System.Drawing.Bitmap[]]$gifFrames, 36)
    foreach ($fb in $gifFrames) { $fb.Dispose() }
    Write-Host "Paperdoll QA animation -> $gifAbs" -ForegroundColor Green
}

foreach ($bmp in $texCache.Values) { $bmp.Dispose() }
$fontSmall.Dispose(); $fontTitle.Dispose(); $ink.Dispose(); $dim.Dispose()
