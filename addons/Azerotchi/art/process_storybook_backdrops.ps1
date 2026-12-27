<#
.SYNOPSIS
    Packs Vibrant Lineless Cozy Gouache backdrop master paintings into
    addons/Azerotchi/src/Textures/backdrops_storybook.tga (4x4 atlas of 256x256 tiles, RLE Type-10 TGA).
.DESCRIPTION
    Each 256x256 tile is painted with a 2px edge-replicated gutter (inner 252x252 artwork +
    2px clamped border on all 4 sides) so LINEAR filtering with gutterPx = 2 never bleeds
    across neighboring biome tiles!
#>
[CmdletBinding()]
param(
    [int]$TileSize = 256,
    [int]$GutterPx = 2
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

if (-not ("StorybookBackdropPacker" -as [type])) {
    $csharp = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class StorybookBackdropPacker
{
    public static Bitmap ResizeWithClampedGutter(Bitmap src, int tileSize, int gutterPx)
    {
        int inner = tileSize - gutterPx * 2;
        var tile = new Bitmap(tileSize, tileSize, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(tile))
        {
            g.Clear(Color.Transparent);
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.SmoothingMode = SmoothingMode.HighQuality;
            g.DrawImage(src, new Rectangle(gutterPx, gutterPx, inner, inner), new Rectangle(0, 0, src.Width, src.Height), GraphicsUnit.Pixel);
        }

        if (gutterPx <= 0) return tile;

        var bd = tile.LockBits(new Rectangle(0, 0, tileSize, tileSize), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        byte[] buf = new byte[bd.Stride * tileSize];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);

        // Clamp horizontal edges
        for (int y = gutterPx; y < tileSize - gutterPx; y++)
        {
            int rowOff = y * bd.Stride;
            int leftSrc = rowOff + gutterPx * 4;
            int rightSrc = rowOff + (tileSize - gutterPx - 1) * 4;
            for (int gx = 0; gx < gutterPx; gx++)
            {
                Buffer.BlockCopy(buf, leftSrc, buf, rowOff + gx * 4, 4);
                Buffer.BlockCopy(buf, rightSrc, buf, rowOff + (tileSize - 1 - gx) * 4, 4);
            }
        }
        // Clamp vertical edges
        int topSrcRow = gutterPx * bd.Stride;
        int botSrcRow = (tileSize - gutterPx - 1) * bd.Stride;
        for (int gy = 0; gy < gutterPx; gy++)
        {
            Buffer.BlockCopy(buf, topSrcRow, buf, gy * bd.Stride, tileSize * 4);
            Buffer.BlockCopy(buf, botSrcRow, buf, (tileSize - 1 - gy) * bd.Stride, tileSize * 4);
        }

        Marshal.Copy(buf, 0, bd.Scan0, buf.Length);
        tile.UnlockBits(bd);
        return tile;
    }

    public static void SaveTgaRle10(Bitmap bmp, string outPath)
    {
        int w = bmp.Width, h = bmp.Height;
        var bd = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] src = new byte[bd.Stride * h];
        Marshal.Copy(bd.Scan0, src, 0, src.Length);
        bmp.UnlockBits(bd);

        byte[] header = new byte[18];
        header[2] = 10;
        header[12] = (byte)(w & 0xFF);
        header[13] = (byte)((w >> 8) & 0xFF);
        header[14] = (byte)(h & 0xFF);
        header[15] = (byte)((h >> 8) & 0xFF);
        header[16] = 32;
        header[17] = 0x28;

        using (var fs = new FileStream(outPath, FileMode.Create, FileAccess.Write))
        using (var bw = new BinaryWriter(fs))
        {
            bw.Write(header);
            for (int y = 0; y < h; y++)
            {
                int rowOff = y * bd.Stride;
                int x = 0;
                while (x < w)
                {
                    int p0 = rowOff + x * 4;
                    byte b0 = src[p0], g0 = src[p0 + 1], r0 = src[p0 + 2], a0 = src[p0 + 3];
                    int run = 1;
                    while (x + run < w && run < 128)
                    {
                        int pn = rowOff + (x + run) * 4;
                        if (src[pn] == b0 && src[pn + 1] == g0 && src[pn + 2] == r0 && src[pn + 3] == a0)
                            run++;
                        else
                            break;
                    }
                    if (run >= 2)
                    {
                        bw.Write((byte)(0x80 | (run - 1)));
                        bw.Write(b0); bw.Write(g0); bw.Write(r0); bw.Write(a0);
                        x += run;
                    }
                    else
                    {
                        int rawStart = x;
                        int rawLen = 1;
                        while (x + rawLen < w && rawLen < 128)
                        {
                            if (x + rawLen + 1 < w)
                            {
                                int pa = rowOff + (x + rawLen) * 4;
                                int pb = rowOff + (x + rawLen + 1) * 4;
                                if (src[pa] == src[pb] && src[pa + 1] == src[pb + 1] && src[pa + 2] == src[pb + 2] && src[pa + 3] == src[pb + 3])
                                    break;
                            }
                            rawLen++;
                        }
                        bw.Write((byte)(rawLen - 1));
                        bw.Write(src, rowOff + rawStart * 4, rawLen * 4);
                        x += rawLen;
                    }
                }
            }
        }
    }
}
'@
    Add-Type -TypeDefinition $csharp -ReferencedAssemblies @("System.Drawing")
}

$artDir = $PSScriptRoot
$srcDir = Join-Path $artDir "backdrops"
$outPath = Join-Path (Join-Path (Split-Path -Parent $artDir) "src\Textures") "backdrops_storybook.tga"

# Canonical 4x4 grid matching Assets.BACKDROP_CELLS
$cells = [ordered]@{
    forest     = @(0, 0)
    inn        = @(1, 0)
    sky        = @(2, 0)
    ocean      = @(3, 0)
    snow       = @(0, 1)
    dungeon    = @(1, 1)
    underwater = @(2, 1)
    camp       = @(3, 1)
    desert     = @(0, 2)
    jungle     = @(1, 2)
    spooky     = @(2, 2)
    volcanic   = @(3, 2)
    coastal    = @(0, 3)
    graveyard  = @(1, 3)
    zephras    = @(2, 3)
}

$atlas = [System.Drawing.Bitmap]::new($TileSize * 4, $TileSize * 4, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($atlas)
$g.Clear([System.Drawing.Color]::Transparent)
$g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy

$packed = @()
foreach ($id in $cells.Keys) {
    $master = Join-Path $srcDir ("${id}_master.png")
    if (-not (Test-Path -LiteralPath $master -PathType Leaf)) { continue }
    $src = [System.Drawing.Bitmap]::new($master)
    try {
        $tile = [StorybookBackdropPacker]::ResizeWithClampedGutter($src, $TileSize, $GutterPx)
        try {
            $col = $cells[$id][0]
            $row = $cells[$id][1]
            $g.DrawImage($tile, $col * $TileSize, $row * $TileSize, $TileSize, $TileSize)
            $packed += $id
        } finally {
            $tile.Dispose()
        }
    } finally {
        $src.Dispose()
    }
}
$g.Dispose()

[StorybookBackdropPacker]::SaveTgaRle10($atlas, $outPath)
$atlas.Dispose()

$kb = [Math]::Round((Get-Item -LiteralPath $outPath).Length / 1024.0, 1)
Write-Host ("Packed {0} Storybook backdrop(s) [{1}] -> {2} ({3} KB, 4x4 of {4}px, {5}px clamped gutter)" -f $packed.Count, ($packed -join ", "), $outPath, $kb, $TileSize, $GutterPx) -ForegroundColor Green

# Optional 2x HiDPI Daycare Playpen meadow (448x128 artwork inside 512x128 power-of-two RLE Type-10 TGA)
$daycareMaster = Join-Path $srcDir "daycare_playpen_master.png"
if (Test-Path -LiteralPath $daycareMaster -PathType Leaf) {
    $dcOut = Join-Path (Join-Path (Split-Path -Parent $artDir) "src\Textures") "daycare_playpen_storybook.tga"
    $dcSrc = [System.Drawing.Bitmap]::new($daycareMaster)
    try {
        $dcTex = [System.Drawing.Bitmap]::new(512, 128, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $gdc = [System.Drawing.Graphics]::FromImage($dcTex)
        $gdc.Clear([System.Drawing.Color]::Transparent)
        $gdc.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $gdc.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $gdc.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        # Aspect-fill crop to 448:128 (3.5:1) anchored slightly toward bottom so foreground meadow stays generous
        $targetAsp = 448.0 / 128.0
        $srcAsp = [double]$dcSrc.Width / [double]$dcSrc.Height
        if ($srcAsp -gt $targetAsp) {
            $cropW = [int][Math]::Round($dcSrc.Height * $targetAsp)
            $cropRect = [System.Drawing.Rectangle]::new([int](($dcSrc.Width - $cropW) / 2), 0, $cropW, $dcSrc.Height)
        } else {
            $cropH = [int][Math]::Round($dcSrc.Width / $targetAsp)
            $cropY = [int][Math]::Round(($dcSrc.Height - $cropH) * 0.40)
            $cropRect = [System.Drawing.Rectangle]::new(0, $cropY, $dcSrc.Width, $cropH)
        }
        $gdc.DrawImage($dcSrc, [System.Drawing.Rectangle]::new(0, 0, 448, 128), $cropRect, [System.Drawing.GraphicsUnit]::Pixel)
        # Replicate right edge column (x=447) into x=448..451 so LINEAR sampling at u2=448/512 never bleeds transparent!
        for ($rx = 448; $rx -lt 452; $rx++) {
            $gdc.DrawImage($dcTex, [System.Drawing.Rectangle]::new($rx, 0, 1, 128), [System.Drawing.Rectangle]::new(447, 0, 1, 128), [System.Drawing.GraphicsUnit]::Pixel)
        }
        $gdc.Dispose()
        [StorybookBackdropPacker]::SaveTgaRle10($dcTex, $dcOut)
        $dcTex.Dispose()
        $dcKb = [Math]::Round((Get-Item -LiteralPath $dcOut).Length / 1024.0, 1)
        Write-Host ("Packed Storybook Daycare Playpen -> {0} ({1} KB, 448x128 in 512x128 RLE-10)" -f $dcOut, $dcKb) -ForegroundColor Green
    } finally {
        $dcSrc.Dispose()
    }
}
