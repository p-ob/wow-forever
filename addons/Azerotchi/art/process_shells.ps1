<#
.SYNOPSIS
    Converts bespoke 3D sculpted shell source images under addons/Azerotchi/art/shells/
    into alpha-masked, screen-aligned 512x512 RGBA TGA textures under
    addons/Azerotchi/src/Textures/.

.DESCRIPTION
    Each source image (1024x1024 square JPG/PNG on a uniform dark navy background) is:
      1. Flood-fill alpha-masked from the outer border and the top keyring hole
         (preserving all dark leather/iron interiors without accidental transparency).
      2. Softly anti-aliased along the outer silhouette edge.
      3. High-quality bicubic downsampled to 512x512 (2x HiDPI supersampling for the
         256x256 in-game shell frame).
      4. Cleared in the exact ShellUI.lua screen cavity (x: 136..375, y: 160..347)
         to translucent dark backing so live backdrops & sprites render cleanly.
      5. Exported as a 32-bit BGRA top-down TGA.

.EXAMPLE
    .\addons\Azerotchi\art\process_shells.ps1
#>
[CmdletBinding()]
param(
    [int]$TargetSize = 512
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

$artDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcShellsDir = Join-Path $artDir "shells"
$texDir = Join-Path (Split-Path -Parent $artDir) "src\Textures"

$shells = @(
    @{ Id = "bronze";    OutFile = "shell.tga" },
    @{ Id = "stormwind"; OutFile = "shell_stormwind.tga" },
    @{ Id = "orgrimmar"; OutFile = "shell_orgrimmar.tga" },
    @{ Id = "dalaran";   OutFile = "shell_dalaran.tga" },
    @{ Id = "emerald";   OutFile = "shell_emerald.tga" }
)

# Inline C# helper for fast pixel flood-fill alpha masking + bicubic resize + TGA write
$csharp = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class ShellProcessor
{
    private static double ColorDist(byte r1, byte g1, byte b1, double r2, double g2, double b2)
    {
        double dr = r1 - r2;
        double dg = g1 - g2;
        double db = b1 - b2;
        return Math.Sqrt(dr * dr + dg * dg + db * db);
    }

    public static void ProcessShell(string inputPath, string outputTgaPath, int targetSize)
    {
        using (var srcRaw = new Bitmap(inputPath))
        {
            // First normalize to 1024x1024 32bpp ARGB for consistent masking
            int workSize = 1024;
            using (var work = new Bitmap(workSize, workSize, PixelFormat.Format32bppArgb))
            {
                using (var g = Graphics.FromImage(work))
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    g.SmoothingMode = SmoothingMode.HighQuality;
                    g.DrawImage(srcRaw, 0, 0, workSize, workSize);
                }

                var rect = new Rectangle(0, 0, workSize, workSize);
                var data = work.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
                int byteCount = workSize * workSize * 4;
                byte[] px = new byte[byteCount];
                Marshal.Copy(data.Scan0, px, 0, byteCount);

                // Sample corner background color (BGRA layout in Format32bppArgb)
                int[] corners = new int[] {
                    0,
                    (workSize - 1) * 4,
                    ((workSize - 1) * workSize) * 4,
                    ((workSize - 1) * workSize + (workSize - 1)) * 4
                };
                double bgR = 0, bgG = 0, bgB = 0;
                foreach (int ci in corners)
                {
                    bgB += px[ci];
                    bgG += px[ci + 1];
                    bgR += px[ci + 2];
                }
                bgR /= 4.0; bgG /= 4.0; bgB /= 4.0;

                // BFS flood-fill from image border + keyring inner hole center (512, 80)
                bool[] isBg = new bool[workSize * workSize];
                var q = new Queue<int>(workSize * 8);

                Action<int, int> tryEnqueue = (x, y) =>
                {
                    if (x < 0 || x >= workSize || y < 0 || y >= workSize) return;
                    int idx = y * workSize + x;
                    if (isBg[idx]) return;
                    int bi = idx * 4;
                    double d = ColorDist(px[bi + 2], px[bi + 1], px[bi], bgR, bgG, bgB);
                    if (d < 30.0)
                    {
                        isBg[idx] = true;
                        q.Enqueue(idx);
                    }
                };

                for (int x = 0; x < workSize; x++)
                {
                    tryEnqueue(x, 0);
                    tryEnqueue(x, workSize - 1);
                }
                for (int y = 0; y < workSize; y++)
                {
                    tryEnqueue(0, y);
                    tryEnqueue(workSize - 1, y);
                }
                // Seed keyring inner opening (scan small patch around cx=512, cy=80)
                for (int dy = -12; dy <= 12; dy++)
                {
                    for (int dx = -12; dx <= 12; dx++)
                    {
                        tryEnqueue(512 + dx, 80 + dy);
                    }
                }

                int[] dx4 = new int[] { 1, -1, 0, 0 };
                int[] dy4 = new int[] { 0, 0, 1, -1 };
                while (q.Count > 0)
                {
                    int idx = q.Dequeue();
                    int x = idx % workSize;
                    int y = idx / workSize;
                    for (int k = 0; k < 4; k++)
                    {
                        tryEnqueue(x + dx4[k], y + dy4[k]);
                    }
                }

                // Clear background alpha and soften 2px boundary fringe
                for (int y = 0; y < workSize; y++)
                {
                    for (int x = 0; x < workSize; x++)
                    {
                        int idx = y * workSize + x;
                        int bi = idx * 4;
                        if (isBg[idx])
                        {
                            px[bi] = 0; px[bi + 1] = 0; px[bi + 2] = 0; px[bi + 3] = 0;
                        }
                        else
                        {
                            // Check if adjacent to background for clean anti-aliased edge
                            bool nearBg = false;
                            for (int dy = -2; dy <= 2 && !nearBg; dy++)
                            {
                                int ny = y + dy;
                                if (ny < 0 || ny >= workSize) continue;
                                for (int dx = -2; dx <= 2; dx++)
                                {
                                    int nx = x + dx;
                                    if (nx < 0 || nx >= workSize) continue;
                                    if (isBg[ny * workSize + nx]) { nearBg = true; break; }
                                }
                            }
                            if (nearBg)
                            {
                                double d = ColorDist(px[bi + 2], px[bi + 1], px[bi], bgR, bgG, bgB);
                                if (d < 52.0)
                                {
                                    double t = Math.Max(0.0, Math.Min(1.0, (d - 24.0) / 28.0));
                                    px[bi + 3] = (byte)Math.Round(t * 255.0);
                                }
                            }
                        }
                    }
                }

                Marshal.Copy(px, 0, data.Scan0, byteCount);
                work.UnlockBits(data);

                // Downsample to targetSize x targetSize (512x512) with high-quality bicubic
                using (var dst = new Bitmap(targetSize, targetSize, PixelFormat.Format32bppArgb))
                {
                    using (var g = Graphics.FromImage(dst))
                    {
                        g.CompositingMode = CompositingMode.SourceCopy;
                        g.CompositingQuality = CompositingQuality.HighQuality;
                        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                        g.DrawImage(work, 0, 0, targetSize, targetSize);
                    }

                    var dRect = new Rectangle(0, 0, targetSize, targetSize);
                    var dData = dst.LockBits(dRect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
                    byte[] outPx = new byte[targetSize * targetSize * 4];
                    Marshal.Copy(dData.Scan0, outPx, 0, outPx.Length);

                    // Clear exact ShellUI.lua screen cavity (68..188, 80..174 in 256-space)
                    double scale = targetSize / 256.0;
                    int sx0 = (int)Math.Round(68 * scale);
                    int sy0 = (int)Math.Round(80 * scale);
                    int sx1 = (int)Math.Round(188 * scale);
                    int sy1 = (int)Math.Round(174 * scale);
                    for (int y = sy0; y < sy1; y++)
                    {
                        for (int x = sx0; x < sx1; x++)
                        {
                            int bi = (y * targetSize + x) * 4;
                            outPx[bi]     = 14;  // B
                            outPx[bi + 1] = 14;  // G
                            outPx[bi + 2] = 16;  // R
                            outPx[bi + 3] = 238; // A
                        }
                    }

                    dst.UnlockBits(dData);

                    // Write uncompressed 32-bit BGRA top-down TGA
                    byte[] header = new byte[18];
                    header[2] = 2; // uncompressed true-color
                    header[12] = (byte)(targetSize & 0xFF);
                    header[13] = (byte)((targetSize >> 8) & 0xFF);
                    header[14] = (byte)(targetSize & 0xFF);
                    header[15] = (byte)((targetSize >> 8) & 0xFF);
                    header[16] = 32; // 32bpp BGRA
                    header[17] = 0x28; // top-down origin + 8-bit alpha

                    using (var fs = File.Create(outputTgaPath))
                    {
                        fs.Write(header, 0, header.Length);
                        fs.Write(outPx, 0, outPx.Length);
                    }
                }
            }
        }
    }

    public static void ExtractRuneGlowMask(string bronzePath, string outputTgaPath, int targetSize)
    {
        using (var srcRaw = new Bitmap(bronzePath))
        {
            int workSize = 1024;
            using (var work = new Bitmap(workSize, workSize, PixelFormat.Format32bppArgb))
            {
                using (var g = Graphics.FromImage(work))
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.DrawImage(srcRaw, 0, 0, workSize, workSize);
                }

                var rect = new Rectangle(0, 0, workSize, workSize);
                var data = work.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                byte[] px = new byte[workSize * workSize * 4];
                Marshal.Copy(data.Scan0, px, 0, px.Length);
                work.UnlockBits(data);

                // Extract bright amber flank runes into a 256x256 float intensity buffer
                double[] core = new double[targetSize * targetSize];
                double scale = (double)workSize / targetSize;

                for (int ty = 0; ty < targetSize; ty++)
                {
                    int sy = (int)Math.Round((ty + 0.5) * scale);
                    if (sy < 420 || sy > 805) continue;
                    double ny = (sy - 552.0) / 424.0;
                    double rx = 384.0 * (1.0 + ny * 0.14);

                    for (int tx = 0; tx < targetSize; tx++)
                    {
                        int sx = (int)Math.Round((tx + 0.5) * scale);
                        if (sx >= 242 && sx <= 782) continue; // strictly outside vertical screen bezel bars
                        double nx = (sx - 512.0) / rx;
                        double d = nx * nx + ny * ny;
                        if (d < 0.50 || d > 0.805) continue; // strictly inside leather flank panels, excluding outer bronze rim

                        int bi = (sy * workSize + sx) * 4;
                        double b = px[bi];
                        double g = px[bi + 1];
                        double r = px[bi + 2];

                        // Bright warm amber rune pixels pop sharply above dark espresso leather
                        double rScore = Math.Max(0.0, Math.Min(1.0, (r - 140.0) / 100.0));
                        double warmScore = Math.Max(0.0, Math.Min(1.0, ((r - b) - 55.0) / 85.0));
                        double gScore = Math.Max(0.0, Math.Min(1.0, (g - 75.0) / 95.0));
                        double v = rScore * warmScore * gScore;
                        if (v > 0.04)
                        {
                            core[ty * targetSize + tx] = v;
                        }
                    }
                }

                // Soft bloom pass around extracted rune cores
                byte[] outPx = new byte[targetSize * targetSize * 4];
                int blurR = 5;
                for (int y = 0; y < targetSize; y++)
                {
                    for (int x = 0; x < targetSize; x++)
                    {
                        double cVal = core[y * targetSize + x];
                        double bloom = 0.0;
                        double wSum = 0.0;
                        for (int dy = -blurR; dy <= blurR; dy++)
                        {
                            int ny = y + dy;
                            if (ny < 0 || ny >= targetSize) continue;
                            for (int dx = -blurR; dx <= blurR; dx++)
                            {
                                int nx = x + dx;
                                if (nx < 0 || nx >= targetSize) continue;
                                double dist2 = dx * dx + dy * dy;
                                if (dist2 > blurR * blurR) continue;
                                double w = Math.Exp(-dist2 / 6.5);
                                bloom += core[ny * targetSize + nx] * w;
                                wSum += w;
                            }
                        }
                        if (wSum > 0) bloom /= wSum;
                        double combined = Math.Min(1.0, cVal * 1.15 + bloom * 1.45);
                        if (combined > 0.015)
                        {
                            byte a = (byte)Math.Round(combined * 255.0);
                            int bi = (y * targetSize + x) * 4;
                            outPx[bi]     = 255; // B (white mask, tinted via SetVertexColor)
                            outPx[bi + 1] = 255; // G
                            outPx[bi + 2] = 255; // R
                            outPx[bi + 3] = a;   // A
                        }
                    }
                }

                byte[] header = new byte[18];
                header[2] = 2;
                header[12] = (byte)(targetSize & 0xFF);
                header[13] = (byte)((targetSize >> 8) & 0xFF);
                header[14] = (byte)(targetSize & 0xFF);
                header[15] = (byte)((targetSize >> 8) & 0xFF);
                header[16] = 32;
                header[17] = 0x28;

                using (var fs = File.Create(outputTgaPath))
                {
                    fs.Write(header, 0, header.Length);
                    fs.Write(outPx, 0, outPx.Length);
                }
            }
        }
    }
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies @("System.Drawing")

$bronzeSrc = $null
foreach ($s in $shells) {
    $srcPath = $null
    foreach ($ext in @(".png", ".jpg", ".jpeg")) {
        $cand = Join-Path $srcShellsDir ($s.Id + $ext)
        if (Test-Path $cand) { $srcPath = $cand; break }
    }
    if (-not $srcPath) {
        throw "Missing source shell image for '$($s.Id)' under $srcShellsDir"
    }
    if ($s.Id -eq "bronze") { $bronzeSrc = $srcPath }
    $outPath = Join-Path $texDir $s.OutFile
    [ShellProcessor]::ProcessShell($srcPath, $outPath, $TargetSize)
    Write-Host "Processed $($s.Id) -> $($s.OutFile) ($($TargetSize)x$($TargetSize) TGA)"
}

if ($bronzeSrc) {
    $runeOut = Join-Path $texDir "shell_runes.tga"
    [ShellProcessor]::ExtractRuneGlowMask($bronzeSrc, $runeOut, 256)
    Write-Host "Extracted shared flank rune glow mask -> shell_runes.tga (256x256 TGA)"
}
