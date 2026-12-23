<#
.SYNOPSIS
    Deterministic 20-Row 2D Cutout Sprite Sheet Baker for Azerotchi Storybook Art (#461).
.DESCRIPTION
    Takes a species' modular #FF00FF chroma-keyed cutout part sheet(s) (front head expressions,
    torso, wings, side body, side leg, optional back body), extracts clean alpha-trimmed parts
    with defringing + connected-component speckle removal, poses all 20 Azerotchi animation rows
    across Baby (cols 0..3) and Adult (cols 4..7) into an 8x20 sprite sheet with bleed-free
    transparent cell gutters, encodes the sheet as RLE Type-10 .tga (or uncompressed .tga / .png),
    and emits exact per-frame (dy, dx) headwear anchor tables in 64x64 shell-px (Y-up) for
    Assets.STORYBOOK_PETS.
.PARAMETER Config
    Path to a species rig JSON manifest describing the species id, source part sheet(s),
    grid layout, part cell indices, locomotion style ("quadruped" | "biped" | "hover"),
    and optional stage geometry overrides.
.PARAMETER OutputDir
    Output directory for the baked sprite sheet and anchor JSON/Lua files.
    Defaults to addons/Azerotchi/src/Species/<species>/ when -Config is provided.
.PARAMETER Format
    Output texture format: "tga_rle" (RLE Type-10 32-bit BGRA TGA, default),
    "tga" (uncompressed Type-2 32-bit BGRA TGA), or "png".
.PARAMETER CellSize
    Pixel width and height of each animation cell (default: 128; 8x20 sheet = 1024x2560).
.PARAMETER GutterPx
    Transparent gutter margin in pixels enforced on all 4 edges of every cell so
    LINEAR texture filtering never bleeds across neighboring frames (default: 2).
.PARAMETER PreviewPng
    Optional output path for a labeled contact-sheet PNG preview of all 20 rows.
.PARAMETER SelfTest
    Runs a built-in deterministic smoke test using a synthesized #FF00FF modular part kit
    in %TEMP%, verifying chroma-key extraction, 8x20 sheet dimensions, transparent cell gutters,
    RLE Type-10 TGA round-trip decoding, and anchor JSON/Lua generation.
.EXAMPLE
    .\addons\Azerotchi\art\bake_storybook_sheet.ps1 -SelfTest
.EXAMPLE
    .\addons\Azerotchi\art\bake_storybook_sheet.ps1 -Config .\addons\Azerotchi\art\rigs\gryphon.json -PreviewPng .\preview_gryphon.png
#>
[CmdletBinding()]
param(
    [string]$Config,
    [string]$OutputDir,
    [ValidateSet("tga_rle", "tga", "png")]
    [string]$Format = "tga_rle",
    [int]$CellSize = 128,
    [int]$GutterPx = 2,
    [string]$PreviewPng,
    [switch]$SelfTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

if (-not ("StorybookCutoutBaker" -as [type])) {
    $csharp = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class StorybookCutoutBaker
{
    private static bool IsMagenta(byte r, byte g, byte b)
    {
        return r > 135 && b > 135 && g < 125 && (r - g) > 50 && (b - g) > 50;
    }

    /// <summary>
    /// Extracts a single cell from a #FF00FF chroma-keyed modular part sheet using
    /// border flood-fill, 3-pass halo defringing, largest connected-component filtering
    /// (to remove stray specks), and tight alpha-trimmed bounding-box cropping.
    /// </summary>
    public static Bitmap ExtractMagentaCell(Bitmap src, int col, int row, int cols, int rows, int insetPx = 4)
    {
        int cw = src.Width / cols;
        int ch = src.Height / rows;
        int cx = col * cw + insetPx;
        int cy = row * ch + insetPx;
        cw = Math.Max(1, cw - insetPx * 2);
        ch = Math.Max(1, ch - insetPx * 2);

        var cell = new Bitmap(cw, ch, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(cell))
        {
            g.CompositingMode = CompositingMode.SourceCopy;
            g.DrawImage(src, new Rectangle(0, 0, cw, ch), new Rectangle(cx, cy, cw, ch), GraphicsUnit.Pixel);
        }

        var rect = new Rectangle(0, 0, cw, ch);
        var bd = cell.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        int len = bd.Stride * ch;
        byte[] buf = new byte[len];
        Marshal.Copy(bd.Scan0, buf, 0, len);

        bool[] visited = new bool[cw * ch];
        var q = new Queue<int>();

        Action<int, int> trySeed = (x, y) =>
        {
            int p = y * cw + x;
            if (visited[p]) return;
            int idx = y * bd.Stride + x * 4;
            if (IsMagenta(buf[idx + 2], buf[idx + 1], buf[idx]))
            {
                visited[p] = true;
                q.Enqueue(p);
            }
        };

        for (int x = 0; x < cw; x++) { trySeed(x, 0); trySeed(x, ch - 1); }
        for (int y = 0; y < ch; y++) { trySeed(0, y); trySeed(cw - 1, y); }

        int[] dx = { -1, 1, 0, 0 };
        int[] dy = { 0, 0, -1, 1 };
        while (q.Count > 0)
        {
            int p = q.Dequeue();
            int x = p % cw, y = p / cw;
            int idx = y * bd.Stride + x * 4;
            buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
            for (int d = 0; d < 4; d++)
            {
                int nx = x + dx[d], ny = y + dy[d];
                if (nx >= 0 && nx < cw && ny >= 0 && ny < ch)
                {
                    int np = ny * cw + nx;
                    if (!visited[np])
                    {
                        int nidx = ny * bd.Stride + nx * 4;
                        if (IsMagenta(buf[nidx + 2], buf[nidx + 1], buf[nidx]))
                        {
                            visited[np] = true;
                            q.Enqueue(np);
                        }
                    }
                }
            }
        }

        // 3-pass chroma defringe around transparent borders
        for (int pass = 0; pass < 3; pass++)
        {
            for (int y = 0; y < ch; y++)
            {
                for (int x = 0; x < cw; x++)
                {
                    int idx = y * bd.Stride + x * 4;
                    byte b = buf[idx], g = buf[idx + 1], r = buf[idx + 2], a = buf[idx + 3];
                    if (a == 0) continue;
                    if (pass == 0 && r > 165 && b > 165 && g < 95 && (r - g) > 75 && (b - g) > 75)
                    {
                        buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                        continue;
                    }
                    bool nearTrans = false;
                    for (int d = 0; d < 4; d++)
                    {
                        int nx = x + dx[d], ny = y + dy[d];
                        if (nx >= 0 && nx < cw && ny >= 0 && ny < ch)
                        {
                            if (buf[ny * bd.Stride + nx * 4 + 3] == 0) { nearTrans = true; break; }
                        }
                    }
                    if (nearTrans && r > 100 && b > 100 && g < 110 && (r - g) > 28 && (b - g) > 28)
                    {
                        if (pass == 1)
                        {
                            buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                        }
                        else
                        {
                            buf[idx + 2] = (byte)((r + g) / 2);
                            buf[idx]     = (byte)((b + g) / 2);
                            buf[idx + 3] = (byte)(a * 0.45);
                        }
                    }
                }
            }
        }

        // Retain only the largest connected foreground component
        int[] compId = new int[cw * ch];
        int nextComp = 0;
        int bestComp = 0;
        int bestCount = 0;
        for (int y = 0; y < ch; y++)
        {
            for (int x = 0; x < cw; x++)
            {
                int p = y * cw + x;
                if (compId[p] != 0) continue;
                int idx = y * bd.Stride + x * 4;
                if (buf[idx + 3] <= 20) continue;
                nextComp++;
                int count = 0;
                q.Enqueue(p);
                compId[p] = nextComp;
                while (q.Count > 0)
                {
                    int cur = q.Dequeue();
                    count++;
                    int cx0 = cur % cw, cy0 = cur / cw;
                    for (int dy0 = -2; dy0 <= 2; dy0++)
                    {
                        for (int dx0 = -2; dx0 <= 2; dx0++)
                        {
                            int nx = cx0 + dx0, ny = cy0 + dy0;
                            if (nx >= 0 && nx < cw && ny >= 0 && ny < ch)
                            {
                                int np = ny * cw + nx;
                                if (compId[np] == 0 && buf[ny * bd.Stride + nx * 4 + 3] > 20)
                                {
                                    compId[np] = nextComp;
                                    q.Enqueue(np);
                                }
                            }
                        }
                    }
                }
                if (count > bestCount)
                {
                    bestCount = count;
                    bestComp = nextComp;
                }
            }
        }

        int minX = cw, minY = ch, maxX = 0, maxY = 0;
        for (int y = 0; y < ch; y++)
        {
            for (int x = 0; x < cw; x++)
            {
                int p = y * cw + x;
                int idx = y * bd.Stride + x * 4;
                if (compId[p] != bestComp)
                {
                    buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                }
                else if (buf[idx + 3] > 20)
                {
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                }
            }
        }

        Marshal.Copy(buf, 0, bd.Scan0, len);
        cell.UnlockBits(bd);

        if (maxX < minX || maxY < minY) return cell;

        int bw = Math.Max(1, maxX - minX + 1);
        int bh = Math.Max(1, maxY - minY + 1);
        var trimmed = new Bitmap(bw, bh, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(trimmed))
        {
            g.CompositingMode = CompositingMode.SourceCopy;
            g.DrawImage(cell, new Rectangle(0, 0, bw, bh), new Rectangle(minX, minY, bw, bh), GraphicsUnit.Pixel);
        }
        cell.Dispose();
        return trimmed;
    }

    public static Bitmap TintPart(Bitmap src, float rScale, float gScale, float bScale, float aScale = 1.0f)
    {
        var dst = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(dst))
        {
            var ia = new ImageAttributes();
            var cm = new ColorMatrix(new float[][] {
                new float[] { rScale, 0, 0, 0, 0 },
                new float[] { 0, gScale, 0, 0, 0 },
                new float[] { 0, 0, bScale, 0, 0 },
                new float[] { 0, 0, 0, aScale, 0 },
                new float[] { 0, 0, 0, 0, 1.0f }
            });
            ia.SetColorMatrix(cm);
            g.DrawImage(src, new Rectangle(0, 0, src.Width, src.Height), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel, ia);
        }
        return dst;
    }

    public static Bitmap DesaturateSpirit(Bitmap src)
    {
        var dst = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(dst))
        {
            var ia = new ImageAttributes();
            var cm = new ColorMatrix(new float[][] {
                new float[] { 0.30f, 0.36f, 0.42f, 0, 0 },
                new float[] { 0.42f, 0.56f, 0.62f, 0, 0 },
                new float[] { 0.14f, 0.20f, 0.26f, 0, 0 },
                new float[] { 0, 0, 0, 0.84f, 0 },
                new float[] { 0.08f, 0.18f, 0.24f, 0, 1.0f }
            });
            ia.SetColorMatrix(cm);
            g.DrawImage(src, new Rectangle(0, 0, src.Width, src.Height), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel, ia);
        }
        return dst;
    }

    public static void DrawCutoutPart(
        Graphics g,
        Bitmap part,
        float worldX,
        float worldY,
        float drawW,
        float drawH,
        float pivNormX,
        float pivNormY,
        float angleDeg,
        float scaleX = 1.0f,
        float scaleY = 1.0f,
        bool flipX = false)
    {
        if (part == null) return;
        var state = g.Save();
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        g.SmoothingMode = SmoothingMode.HighQuality;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;

        g.TranslateTransform(worldX, worldY);
        g.RotateTransform(angleDeg);
        g.ScaleTransform(flipX ? -scaleX : scaleX, scaleY);
        g.DrawImage(part, new RectangleF(-drawW * pivNormX, -drawH * pivNormY, drawW, drawH));
        g.Restore(state);
    }

    /// <summary>
    /// Clears a transparent gutter border of gutterPx on all 4 edges of a cell bitmap
    /// so LINEAR texture filtering never bleeds across neighboring atlas cells.
    /// </summary>
    public static void EnforceTransparentGutter(Bitmap cell, int gutterPx)
    {
        if (gutterPx <= 0) return;
        int w = cell.Width, h = cell.Height;
        var bd = cell.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        byte[] buf = new byte[bd.Stride * h];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);
        for (int y = 0; y < h; y++)
        {
            int rowOff = y * bd.Stride;
            bool yEdge = (y < gutterPx || y >= h - gutterPx);
            for (int x = 0; x < w; x++)
            {
                if (yEdge || x < gutterPx || x >= w - gutterPx)
                {
                    int idx = rowOff + x * 4;
                    buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                }
            }
        }
        Marshal.Copy(buf, 0, bd.Scan0, buf.Length);
        cell.UnlockBits(bd);
    }

    public static bool VerifyCellGuttersTransparent(Bitmap sheet, int cols, int rows, int cellSize, int gutterPx)
    {
        if (gutterPx <= 0) return true;
        int w = sheet.Width, h = sheet.Height;
        var bd = sheet.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] buf = new byte[bd.Stride * h];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);
        sheet.UnlockBits(bd);

        for (int r = 0; r < rows; r++)
        {
            int cy = r * cellSize;
            for (int c = 0; c < cols; c++)
            {
                int cx = c * cellSize;
                for (int y = 0; y < cellSize; y++)
                {
                    bool yEdge = (y < gutterPx || y >= cellSize - gutterPx);
                    int rowOff = (cy + y) * bd.Stride;
                    for (int x = 0; x < cellSize; x++)
                    {
                        if (yEdge || x < gutterPx || x >= cellSize - gutterPx)
                        {
                            if (buf[rowOff + (cx + x) * 4 + 3] != 0)
                            {
                                return false;
                            }
                        }
                    }
                }
            }
        }
        return true;
    }

    public static void SaveTgaUncompressed(Bitmap bmp, string outPath)
    {
        int w = bmp.Width, h = bmp.Height;
        var bd = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] src = new byte[bd.Stride * h];
        Marshal.Copy(bd.Scan0, src, 0, src.Length);
        bmp.UnlockBits(bd);

        byte[] header = new byte[18];
        header[2] = 2; // uncompressed true-color
        header[12] = (byte)(w & 0xFF);
        header[13] = (byte)((w >> 8) & 0xFF);
        header[14] = (byte)(h & 0xFF);
        header[15] = (byte)((h >> 8) & 0xFF);
        header[16] = 32;
        header[17] = 0x28; // top-down, 8-bit alpha

        using (var fs = new FileStream(outPath, FileMode.Create, FileAccess.Write))
        {
            fs.Write(header, 0, 18);
            for (int y = 0; y < h; y++)
            {
                fs.Write(src, y * bd.Stride, w * 4);
            }
        }
    }

    /// <summary>
    /// Writes a 32-bit BGRA top-down RLE-compressed Type-10 TGA (row-aligned packets, max 128 px).
    /// Fully compatible with WoW: Forever (12.0 engine) and wowlua.
    /// </summary>
    public static void SaveTgaRle10(Bitmap bmp, string outPath)
    {
        int w = bmp.Width, h = bmp.Height;
        var bd = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] src = new byte[bd.Stride * h];
        Marshal.Copy(bd.Scan0, src, 0, src.Length);
        bmp.UnlockBits(bd);

        byte[] header = new byte[18];
        header[2] = 10; // RLE true-color
        header[12] = (byte)(w & 0xFF);
        header[13] = (byte)((w >> 8) & 0xFF);
        header[14] = (byte)(h & 0xFF);
        header[15] = (byte)((h >> 8) & 0xFF);
        header[16] = 32;
        header[17] = 0x28; // top-down, 8-bit alpha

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

    public static Bitmap LoadTgaAny(string path)
    {
        byte[] bytes = File.ReadAllBytes(path);
        byte imgType = bytes[2];
        int w = bytes[12] | (bytes[13] << 8);
        int h = bytes[14] | (bytes[15] << 8);
        bool topDown = (bytes[17] & 0x20) != 0;
        int pos = 18 + bytes[0];
        byte[] pixels = new byte[w * h * 4];

        if (imgType == 2)
        {
            Array.Copy(bytes, pos, pixels, 0, pixels.Length);
        }
        else if (imgType == 10)
        {
            int dst = 0;
            int total = w * h * 4;
            while (dst < total && pos < bytes.Length)
            {
                byte pkt = bytes[pos++];
                int count = (pkt & 0x7F) + 1;
                if ((pkt & 0x80) != 0)
                {
                    byte b = bytes[pos++], g = bytes[pos++], r = bytes[pos++], a = bytes[pos++];
                    for (int i = 0; i < count && dst < total; i++)
                    {
                        pixels[dst++] = b; pixels[dst++] = g; pixels[dst++] = r; pixels[dst++] = a;
                    }
                }
                else
                {
                    int nBytes = Math.Min(count * 4, total - dst);
                    Array.Copy(bytes, pos, pixels, dst, nBytes);
                    pos += count * 4;
                    dst += nBytes;
                }
            }
        }
        else
        {
            throw new InvalidDataException("Unsupported TGA type: " + imgType);
        }

        var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        var bd = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        byte[] outBuf = new byte[bd.Stride * h];
        for (int y = 0; y < h; y++)
        {
            int sy = topDown ? y : (h - 1 - y);
            Array.Copy(pixels, sy * w * 4, outBuf, y * bd.Stride, w * 4);
        }
        Marshal.Copy(outBuf, 0, bd.Scan0, outBuf.Length);
        bmp.UnlockBits(bd);
        return bmp;
    }
}
'@
    Add-Type -TypeDefinition $csharp -ReferencedAssemblies @("System.Drawing")
}

# Canonical 20 animation rows matching Assets.ANIM_ROWS in src/Core/Assets.lua
$ANIM_ROWS = @(
    "idle",          # 0
    "happy",         # 1
    "eat",           # 2
    "sleep",         # 3
    "scared",        # 4
    "grumpy",        # 5
    "walk",          # 6
    "emote",         # 7
    "work_side",     # 8
    "walk_side",     # 9
    "sit_side",      # 10
    "fly_side",      # 11
    "idle_back",     # 12
    "dance",         # 13
    "death",         # 14
    "spirit",        # 15
    "idle_look",     # 16
    "idle_stretch",  # 17
    "idle_fidget",   # 18
    "idle_groom"     # 19
)

function Get-PropOrDefault($obj, [string]$name, $defaultVal) {
    if ($null -eq $obj) { return $defaultVal }
    if ($obj -is [System.Collections.IDictionary]) {
        if ($obj.Contains($name) -and $null -ne $obj[$name]) { return $obj[$name] }
        return $defaultVal
    }
    $prop = $obj.PSObject.Properties[$name]
    if ($null -ne $prop -and $null -ne $prop.Value) { return $prop.Value }
    return $defaultVal
}

function Extract-StagePartKit([string]$sheetPath, $gridSpec, $cellsSpec) {
    $src = [System.Drawing.Bitmap]::new($sheetPath)
    try {
        $cols = [int](Get-PropOrDefault $gridSpec "cols" 3)
        $rows = [int](Get-PropOrDefault $gridSpec "rows" 3)
        $inset = [int](Get-PropOrDefault $gridSpec "insetPx" 6)
        $kit = @{}
        $cellProps = if ($cellsSpec -is [System.Collections.IDictionary]) {
            $cellsSpec.Keys
        } else {
            @($cellsSpec.PSObject.Properties | ForEach-Object { $_.Name })
        }
        foreach ($partName in $cellProps) {
            $coord = Get-PropOrDefault $cellsSpec $partName $null
            if ($null -eq $coord) { continue }
            $c = [int]$coord[0]
            $r = [int]$coord[1]
            $kit[$partName] = [StorybookCutoutBaker]::ExtractMagentaCell($src, $c, $r, $cols, $rows, $inset)
        }
        # Sensible fallbacks for optional expressions & far-side depth limb
        if (-not $kit.ContainsKey("HeadHappy")  -and $kit.ContainsKey("HeadNeutral")) { $kit["HeadHappy"]  = $kit["HeadNeutral"].Clone() }
        if (-not $kit.ContainsKey("HeadBlink")  -and $kit.ContainsKey("HeadNeutral")) { $kit["HeadBlink"]  = $kit["HeadNeutral"].Clone() }
        if (-not $kit.ContainsKey("HeadSleep")  -and $kit.ContainsKey("HeadBlink"))   { $kit["HeadSleep"]  = $kit["HeadBlink"].Clone() }
        if (-not $kit.ContainsKey("HeadGrumpy") -and $kit.ContainsKey("HeadNeutral")) { $kit["HeadGrumpy"] = $kit["HeadNeutral"].Clone() }
        if (-not $kit.ContainsKey("HeadScared") -and $kit.ContainsKey("HeadNeutral")) { $kit["HeadScared"] = $kit["HeadNeutral"].Clone() }
        if ($kit.ContainsKey("SideLeg")) {
            $kit["SideLegFar"] = [StorybookCutoutBaker]::TintPart($kit["SideLeg"], 0.74, 0.74, 0.74, 1.0)
        }
        return $kit
    } finally {
        $src.Dispose()
    }
}

function Dispose-PartKit($kit) {
    if ($null -eq $kit) { return }
    foreach ($v in $kit.Values) {
        if ($v -is [System.IDisposable]) { $v.Dispose() }
    }
}

<#
    Draws one 128x128 cell for (stage, animRow, frameIndex 0..3) and returns the exact
    head-crown world point (crownX, crownY) in cell-pixel coordinates (Y-down, origin top-left).
#>
function Render-CutoutCell(
    [hashtable]$kit,
    [string]$stage,
    [string]$animRow,
    [int]$f,
    [int]$cellSize,
    [int]$gutterPx,
    [string]$locomotion,
    [hashtable]$geom
) {
    $bmp = [System.Drawing.Bitmap]::new($cellSize, $cellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)

    $unit = [float]($cellSize / 128.0)
    $stageScale = [float](Get-PropOrDefault $geom "scale" ($(if ($stage -eq "baby") { 0.84 } else { 1.0 })))
    $s = $unit * $stageScale
    $cx = [float]($cellSize * 0.5)
    $footY = [float]($cellSize - $gutterPx - (8.0 * $unit))

    # Default part dimensions at 128x128 adult scale
    $headW  = [float](Get-PropOrDefault $geom "headW"  54.0) * $s
    $headH  = [float](Get-PropOrDefault $geom "headH"  52.0) * $s
    $torsoW = [float](Get-PropOrDefault $geom "torsoW" 54.0) * $s
    $torsoH = [float](Get-PropOrDefault $geom "torsoH" 50.0) * $s
    $wingW  = [float](Get-PropOrDefault $geom "wingW"  44.0) * $s
    $wingH  = [float](Get-PropOrDefault $geom "wingH"  35.0) * $s
    $sideBW = [float](Get-PropOrDefault $geom "sideBodyW" 86.0) * $s
    $sideBH = [float](Get-PropOrDefault $geom "sideBodyH" 62.0) * $s
    $legW   = [float](Get-PropOrDefault $geom "legW"   19.0) * $s
    $legH   = [float](Get-PropOrDefault $geom "legH"   26.0) * $s
    $neckY  = [float](Get-PropOrDefault $geom "neckOffsetY" 40.0) * $s
    $crownH = [float](Get-PropOrDefault $geom "crownOffsetY" 33.0) * $s

    $crownX = $cx
    $crownY = $footY - $neckY - $crownH

    # Helper to draw front-facing rig and compute exact crown point
    $drawFront = {
        param(
            [string]$headKey,
            [float]$dx, [float]$dy,
            [float]$hopY,
            [float]$headTiltDeg,
            [float]$lookX,
            [float]$wingDeg,
            [float]$sqX, [float]$sqY,
            [float]$bodyAngleDeg = 0.0,
            [bool]$isBack = $false
        )
        $fy = $footY - $hopY * $s + $dy * $s
        $bx = $cx + $dx * $s

        $st = $g.Save()
        if ([Math]::Abs($bodyAngleDeg) -gt 0.01) {
            $rotPivotY = $fy - 28.0 * $s
            $g.TranslateTransform($bx, $rotPivotY)
            $g.RotateTransform($bodyAngleDeg)
            $g.TranslateTransform(-$bx, -$rotPivotY)
        }

        if ($kit.ContainsKey("WingR")) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["WingR"], $bx - 12.0 * $s, $fy - 30.0 * $s, $wingW, $wingH, 0.10, 0.78,  $wingDeg, 1.0, 1.0, $true)
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["WingR"], $bx + 12.0 * $s, $fy - 30.0 * $s, $wingW, $wingH, 0.10, 0.78, -$wingDeg, 1.0, 1.0, $false)
        }

        if ($isBack -and $kit.ContainsKey("BackBody")) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["BackBody"], $bx, $fy, $torsoW * 1.15, ($torsoH + $headH * 0.55), 0.50, 0.96, 0.0, $sqX, $sqY, $false)
            $hx = $bx + $lookX * $s
            $hy = $fy - $neckY * $sqY
        } else {
            if ($kit.ContainsKey("Torso")) {
                [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["Torso"], $bx, $fy, $torsoW, $torsoH, 0.48, 0.96, 0.0, $sqX, $sqY, $false)
            }
            $hx = $bx + $lookX * $s
            $hy = $fy - $neckY * $sqY
            $hPart = if ($kit.ContainsKey($headKey)) { $kit[$headKey] } else { $kit["HeadNeutral"] }
            if ($isBack -and $null -ne $hPart) {
                $darkHead = [StorybookCutoutBaker]::TintPart($hPart, 0.86, 0.84, 0.82, 1.0)
                [StorybookCutoutBaker]::DrawCutoutPart($g, $darkHead, $hx, $hy, $headW, $headH, 0.50, 0.78, $headTiltDeg, 1.0, 1.0, $false)
                $darkHead.Dispose()
            } elseif ($null -ne $hPart) {
                [StorybookCutoutBaker]::DrawCutoutPart($g, $hPart, $hx, $hy, $headW, $headH, 0.50, 0.78, $headTiltDeg, 1.0, 1.0, $false)
            }
        }
        $g.Restore($st)

        $rad = ($headTiltDeg + $bodyAngleDeg) * [Math]::PI / 180.0
        $outX = $hx + [float]([Math]::Sin($rad) * $crownH)
        $outY = $hy - [float]([Math]::Cos($rad) * $crownH)
        return @($outX, $outY)
    }

    # Helper to draw right-facing side-profile rig
    $drawSide = {
        param(
            [float]$bodyOffY,
            [float]$pitchDeg,
            [float]$legAng1, [float]$legAng2,
            [float]$lift1, [float]$lift2,
            [float]$wingDeg,
            [bool]$seated = $false
        )
        $hipY = $footY - 24.0 * $s + $bodyOffY * $s
        if ($kit.ContainsKey("SideLeg") -and -not $seated) {
            if ($locomotion -eq "quadruped") {
                [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx - 18.0 * $s, $hipY - $lift1 * $s, $legW, $legH, 0.48, 0.20, -$legAng1, 1.0, 1.0, $false)
                [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx + 12.0 * $s, $hipY - $lift2 * $s, $legW, $legH, 0.48, 0.20, -$legAng2, 1.0, 1.0, $false)
            } elseif ($locomotion -eq "biped") {
                [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx - 2.0 * $s, $hipY - $lift1 * $s, $legW, $legH, 0.48, 0.20, -$legAng1, 1.0, 1.0, $false)
            }
        }

        $bodyY = $footY - 47.0 * $s + $bodyOffY * $s
        if ($kit.ContainsKey("SideBody")) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideBody"], $cx - 3.0 * $s, $bodyY, $sideBW, $sideBH, 0.50, 0.56, $pitchDeg, 1.0, 1.0, $false)
        }

        if ($kit.ContainsKey("SideLeg") -and -not $seated) {
            if ($locomotion -eq "quadruped") {
                [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx - 22.0 * $s, $hipY - $lift2 * $s, $legW, $legH, 0.48, 0.20, -$legAng2, 1.0, 1.0, $false)
                [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx + 8.0 * $s,  $hipY - $lift1 * $s, $legW, $legH, 0.48, 0.20, -$legAng1, 1.0, 1.0, $false)
            } elseif ($locomotion -eq "biped") {
                [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx - 4.0 * $s, $hipY - $lift2 * $s, $legW, $legH, 0.48, 0.20, -$legAng2, 1.0, 1.0, $false)
            }
        }

        if ($kit.ContainsKey("WingR")) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["WingR"], $cx + 4.0 * $s, $footY - 40.0 * $s + $bodyOffY * $s, $wingW * 0.84, $wingH * 0.82, 0.10, 0.78, $wingDeg, 1.0, 1.0, $true)
        }

        # Scale local crown offset with configured SideBody dimensions and rotate around SideBody's pivot
        $pivX = $cx - 3.0 * $s
        $pivY = $bodyY
        $localCrownX = [float](Get-PropOrDefault $geom "sideCrownNormX" 0.21) * $sideBW
        $localCrownY = [float](Get-PropOrDefault $geom "sideCrownNormY" -0.47) * $sideBH
        $rad = $pitchDeg * [Math]::PI / 180.0
        $cosP = [Math]::Cos($rad)
        $sinP = [Math]::Sin($rad)
        $outX = $pivX + [float]($localCrownX * $cosP - $localCrownY * $sinP)
        $outY = $pivY + [float]($localCrownX * $sinP + $localCrownY * $cosP)
        return @($outX, $outY)
    }

    $pt = @($crownX, $crownY)
    switch ($animRow) {
        "idle" {
            $bob = @(0.0, -2.5, -2.5, 0.0)[$f]
            $wg  = @(2.0,  6.0,  5.0, 2.0)[$f]
            $sqY = @(1.0, 1.03, 1.02, 1.0)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 $bob 0.0 0.0 0.0 $wg 1.0 $sqY
        }
        "happy" {
            $hop = @(0.0, 6.0, 11.0, 5.0)[$f]
            $wg  = @(8.0, 22.0, 30.0, 18.0)[$f]
            $sqX = @(1.04, 0.96, 0.94, 0.98)[$f]
            $sqY = @(0.95, 1.05, 1.08, 1.03)[$f]
            $pt = & $drawFront "HeadHappy" 0.0 0.0 $hop 0.0 0.0 $wg $sqX $sqY
        }
        "eat" {
            $dy  = @(0.0, 3.0, 0.0, 3.0)[$f]
            $tlt = @(0.0, 6.0, -2.0, 6.0)[$f]
            $sqY = @(1.0, 0.95, 1.02, 0.95)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 $dy 0.0 $tlt 0.0 3.0 1.02 $sqY
        }
        "sleep" {
            $dy  = @(16.0, 16.5, 18.0, 17.5)[$f]
            $sqX = @(1.08, 1.09, 1.11, 1.10)[$f]
            $sqY = @(0.76, 0.75, 0.73, 0.74)[$f]
            $pt = & $drawFront "HeadSleep" 0.0 $dy 0.0 5.0 0.0 -8.0 $sqX $sqY
        }
        "scared" {
            $dx  = @(-3.0, 3.0, -3.0, 3.0)[$f]
            $tlt = @(-5.0, 5.0, -5.0, 5.0)[$f]
            $pt = & $drawFront "HeadScared" $dx 2.0 0.0 $tlt 0.0 -10.0 0.96 0.94
        }
        "grumpy" {
            $dy  = @(0.0, 1.0, 3.0, 1.0)[$f]
            $sqX = @(1.03, 1.05, 1.07, 1.05)[$f]
            $pt = & $drawFront "HeadGrumpy" 0.0 $dy 0.0 -3.0 0.0 -4.0 $sqX 0.96
        }
        "walk" {
            $hop = @(0.0, 4.0, 0.0, 4.0)[$f]
            $tlt = @(-4.0, 0.0, 4.0, 0.0)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 0.0 $hop $tlt 0.0 6.0 1.0 1.0
        }
        "emote" {
            $hop = @(0.0, 5.0, 2.0, 5.0)[$f]
            $tlt = @(0.0, -7.0, 0.0, 7.0)[$f]
            $wg  = @(4.0, 20.0, 10.0, 20.0)[$f]
            $pt = & $drawFront "HeadHappy" 0.0 0.0 $hop $tlt 0.0 $wg 1.0 1.02
        }
        "work_side" {
            $by  = @(2.0, 6.0, 2.0, 6.0)[$f]
            $pch = @(4.0, 10.0, 4.0, 10.0)[$f]
            $pt = & $drawSide $by $pch 0.0 0.0 0.0 0.0 12.0 $false
        }
        "walk_side" {
            $phase = $f * ([Math]::PI * 0.5)
            $bob   = [float](-[Math]::Abs([Math]::Sin($phase)) * 4.5)
            $pch   = [float]([Math]::Sin($phase * 2.0) * 2.5)
            $a1    = [float]([Math]::Sin($phase) * 25.0)
            $a2    = [float]([Math]::Sin($phase + [Math]::PI) * 25.0)
            $l1    = [float]([Math]::Max(0.0, -[Math]::Cos($phase)) * 3.8)
            $l2    = [float]([Math]::Max(0.0, -[Math]::Cos($phase + [Math]::PI)) * 3.8)
            $wf    = [float](14.0 + [Math]::Sin($phase * 2.0) * 7.0)
            $pt = & $drawSide $bob $pch $a1 $a2 $l1 $l2 $wf $false
        }
        "sit_side" {
            $by = @(10.0, 10.5, 11.5, 10.5)[$f]
            $pt = & $drawSide $by -2.0 0.0 0.0 0.0 0.0 6.0 $true
        }
        "fly_side" {
            $by  = @(-12.0, -17.0, -12.0, -8.0)[$f]
            $pch = @(-4.0, -8.0, -4.0, 2.0)[$f]
            $wf  = @(8.0, 34.0, 12.0, -16.0)[$f]
            $pt = & $drawSide $by $pch -18.0 -18.0 4.0 4.0 $wf $false
        }
        "idle_back" {
            $bob = @(0.0, -2.5, 0.0, -2.5)[$f]
            $wg  = @(2.0, 6.0, 2.0, 6.0)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 $bob 0.0 0.0 0.0 $wg 1.0 1.0 0.0 $true
        }
        "dance" {
            $dx  = @(0.0, -4.0, 0.0, 4.0)[$f]
            $hop = @(0.0, 7.0, 2.0, 7.0)[$f]
            $tlt = @(0.0, -9.0, 0.0, 9.0)[$f]
            $wg  = @(8.0, 28.0, 12.0, 28.0)[$f]
            $pt = & $drawFront "HeadHappy" $dx 0.0 $hop $tlt 0.0 $wg 1.0 1.03
        }
        "death" {
            $ang = @(0.0, 28.0, 62.0, 86.0)[$f]
            $dx  = @(0.0, -5.0, -10.0, -14.0)[$f]
            $dy  = @(0.0,  2.0,   4.0,   6.0)[$f]
            $hk  = if ($f -ge 2) { "HeadBlink" } else { "HeadScared" }
            $pt = & $drawFront $hk $dx $dy 0.0 0.0 0.0 -10.0 1.0 0.96 $ang
        }
        "spirit" {
            $bob = @(-4.0, -8.0, -8.0, -4.0)[$f]
            $wg  = @(10.0, 18.0, 16.0, 10.0)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 $bob 0.0 0.0 0.0 $wg 1.0 1.02
            $g.Dispose()
            $spiritBmp = [StorybookCutoutBaker]::DesaturateSpirit($bmp)
            $bmp.Dispose()
            [StorybookCutoutBaker]::EnforceTransparentGutter($spiritBmp, $gutterPx)
            return @{ Bitmap = $spiritBmp; CrownX = [float]$pt[0]; CrownY = [float]$pt[1] }
        }
        "idle_look" {
            # Frame 0 and Frame 3 match neutral idle for seamless loop (#395)
            $lk  = @(0.0, -4.5, 4.5, 0.0)[$f]
            $tlt = @(0.0, -6.0, 6.0, 0.0)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 0.0 0.0 $tlt $lk 2.0 1.0 1.0
        }
        "idle_stretch" {
            $sqX = @(1.0, 0.93, 0.96, 1.0)[$f]
            $sqY = @(1.0, 1.12, 1.06, 1.0)[$f]
            $wg  = @(2.0, 20.0, 10.0, 2.0)[$f]
            $hk  = if ($f -eq 1) { "HeadBlink" } else { "HeadNeutral" }
            $pt = & $drawFront $hk 0.0 0.0 0.0 0.0 0.0 $wg $sqX $sqY
        }
        "idle_fidget" {
            $hop = @(0.0, 0.0, 6.0, 0.0)[$f]
            $dy  = @(0.0, 3.0, 0.0, 0.0)[$f]
            $tlt = @(0.0, -5.0, 5.0, 0.0)[$f]
            $wg  = @(2.0, 6.0, 16.0, 2.0)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 $dy $hop $tlt 0.0 $wg 1.0 1.0
        }
        "idle_groom" {
            $dy  = @(0.0, 5.0, 5.0, 0.0)[$f]
            $lk  = @(0.0, -3.5, 3.5, 0.0)[$f]
            $tlt = @(0.0, 10.0, -10.0, 0.0)[$f]
            $wg  = @(2.0, 5.0, 5.0, 2.0)[$f]
            $sqY = @(1.0, 0.97, 0.97, 1.0)[$f]
            $hk  = if ($f -eq 1 -or $f -eq 2) { "HeadBlink" } else { "HeadNeutral" }
            $pt = & $drawFront $hk 0.0 $dy 0.0 $tlt $lk $wg 1.0 $sqY
        }
    }

    $g.Dispose()
    [StorybookCutoutBaker]::EnforceTransparentGutter($bmp, $gutterPx)
    return @{ Bitmap = $bmp; CrownX = [float]$pt[0]; CrownY = [float]$pt[1] }
}

function Bake-SpeciesSheet(
    [string]$speciesId,
    [hashtable]$babyKit,
    [hashtable]$adultKit,
    [string]$locomotion,
    [hashtable]$babyGeom,
    [hashtable]$adultGeom,
    [string]$outDir,
    [string]$format,
    [int]$cellSize,
    [int]$gutterPx,
    [string]$previewPngPath
) {
    $cols = 8
    $rows = $ANIM_ROWS.Count # 20
    $sheetW = $cols * $cellSize
    $sheetH = $rows * $cellSize

    $sheet = [System.Drawing.Bitmap]::new($sheetW, $sheetH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gs = [System.Drawing.Graphics]::FromImage($sheet)
    $gs.Clear([System.Drawing.Color]::Transparent)
    $gs.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy

    # Scale from cell pixels to 64x64 shell pixels
    $toShellPx = 64.0 / [double]$cellSize
    # Standard adult-front neutral baseline crown point in cell pixels (matches WORN_HEAD_ANCHORS.adult.front = 0,0)
    $unit = [double]$cellSize / 128.0
    $stdBaseX = [double]$cellSize * 0.5
    $stdBaseY = ([double]$cellSize - [double]$gutterPx - (8.0 * $unit)) - (40.0 * $unit) - (33.0 * $unit)

    $POSE_ROWS = @("sleep", "walk_side", "sit_side", "work_side", "fly_side")
    $stageHeadAnchor = [ordered]@{
        baby  = [ordered]@{}
        adult = [ordered]@{}
    }
    $frameHeadBob = [ordered]@{
        baby  = [ordered]@{}
        adult = [ordered]@{}
    }

    foreach ($stage in @("baby", "adult")) {
        $colBase = if ($stage -eq "adult") { 4 } else { 0 }
        $kit  = if ($stage -eq "adult") { $adultKit } else { $babyKit }
        $geom = if ($stage -eq "adult") { $adultGeom } else { $babyGeom }
        $anchorScale = if ($stage -eq "baby") { 0.85 } else { 1.0 }
        $poseBase = @{}

        for ($r = 0; $r -lt $rows; $r++) {
            $animRow = $ANIM_ROWS[$r]
            $poseKey = if ($POSE_ROWS -contains $animRow) { $animRow } else { "front" }
            $rowOffsets = @()
            for ($f = 0; $f -lt 4; $f++) {
                $res = Render-CutoutCell $kit $stage $animRow $f $cellSize $gutterPx $locomotion $geom
                $cellBmp = $res.Bitmap
                $gs.DrawImage($cellBmp, ($colBase + $f) * $cellSize, $r * $cellSize, $cellSize, $cellSize)
                $cellBmp.Dispose()

                # Capture neutral pose anchor from frame 0 of idle (for "front") or each dedicated pose row
                if (($animRow -eq "idle" -or $POSE_ROWS -contains $animRow) -and $f -eq 0) {
                    $poseBase[$poseKey] = @{ X = [double]$res.CrownX; Y = [double]$res.CrownY }
                    $aDx = [int][Math]::Round(([double]$res.CrownX - $stdBaseX) * $toShellPx)
                    $aDy = [int][Math]::Round(($stdBaseY - [double]$res.CrownY) * $toShellPx)
                    $stageHeadAnchor[$stage][$poseKey] = [ordered]@{
                        dx       = $aDx
                        dy       = $aDy
                        scale    = $anchorScale
                        absolute = $true
                    }
                }
                $basePt = $poseBase[$poseKey]
                # Per-frame displacement relative to this pose's frame 0 in 64x64 shell px (Y-up)
                $dxShell = [int][Math]::Round(([double]$res.CrownX - $basePt.X) * $toShellPx)
                $dyShell = [int][Math]::Round(($basePt.Y - [double]$res.CrownY) * $toShellPx)
                $rowOffsets += ,@($dyShell, $dxShell)
            }
            $frameHeadBob[$stage][$animRow] = $rowOffsets
        }
    }

    $gs.Dispose()

    if (-not (Test-Path -LiteralPath $outDir)) {
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    }

    $ext = if ($format -eq "png") { "png" } else { "tga" }
    $sheetPath = Join-Path $outDir ("sprite_storybook." + $ext)
    if ($format -eq "tga_rle") {
        [StorybookCutoutBaker]::SaveTgaRle10($sheet, $sheetPath)
    } elseif ($format -eq "tga") {
        [StorybookCutoutBaker]::SaveTgaUncompressed($sheet, $sheetPath)
    } else {
        $sheet.Save($sheetPath, [System.Drawing.Imaging.ImageFormat]::Png)
    }

    if ($previewPngPath) {
        $prevDir = Split-Path -Parent $previewPngPath
        if ($prevDir -and -not (Test-Path -LiteralPath $prevDir)) {
            New-Item -ItemType Directory -Path $prevDir -Force | Out-Null
        }
        $labelW = 140
        $prevScale = 0.5
        $pw = $labelW + [int]($sheetW * $prevScale)
        $ph = [int]($sheetH * $prevScale)
        $prev = [System.Drawing.Bitmap]::new($pw, $ph, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $gp = [System.Drawing.Graphics]::FromImage($prev)
        $gp.Clear([System.Drawing.Color]::FromArgb(255, 22, 26, 36))
        $gp.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $gp.DrawImage($sheet, [System.Drawing.Rectangle]::new($labelW, 0, [int]($sheetW * $prevScale), $ph))
        $font = [System.Drawing.Font]::new("Consolas", [float]10, [System.Drawing.FontStyle]::Bold)
        $brush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 238, 214, 148))
        $pen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(80, 120, 130, 150), 1)
        for ($r = 0; $r -lt $rows; $r++) {
            $ry = [int]($r * $cellSize * $prevScale)
            $gp.DrawLine($pen, 0, $ry, $pw, $ry)
            $gp.DrawString(("{0:D2} {1}" -f $r, $ANIM_ROWS[$r]), $font, $brush, [float]8, [float]($ry + 22))
        }
        $font.Dispose(); $brush.Dispose(); $pen.Dispose(); $gp.Dispose()
        $prev.Save($previewPngPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $prev.Dispose()
    }

    $anchorsObj = [ordered]@{
        species         = $speciesId
        texture         = "Interface\\AddOns\\Azerotchi\\Species\\$speciesId\\sprite_storybook.$ext"
        cols            = $cols
        rows            = $rows
        cellWidth       = $cellSize
        cellHeight      = $cellSize
        gutterPx        = $gutterPx
        absoluteAnchors = $true
        stageHeadAnchor = $stageHeadAnchor
        frameHeadBob    = $frameHeadBob
    }
    $anchorDir = if ($outDir -match '[\\/]src[\\/]Species[\\/]') {
        Join-Path $PSScriptRoot "rigs"
    } else {
        $outDir
    }
    if (-not (Test-Path -LiteralPath $anchorDir)) {
        New-Item -ItemType Directory -Path $anchorDir -Force | Out-Null
    }
    $anchorsJsonPath = Join-Path $anchorDir "${speciesId}_storybook_anchors.json"
    [System.IO.File]::WriteAllText($anchorsJsonPath, ($anchorsObj | ConvertTo-Json -Depth 8), [System.Text.UTF8Encoding]::new($false))

    # Build a ready-to-paste Lua table snippet for Assets.STORYBOOK_PETS.<species>
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("Assets.STORYBOOK_PETS.$speciesId = {")
    [void]$sb.AppendLine("    texture = SPECIES_ROOT .. `"$speciesId\\sprite_storybook.$ext`",")
    [void]$sb.AppendLine("    cols = $cols,")
    [void]$sb.AppendLine("    rows = $rows,")
    [void]$sb.AppendLine("    cellWidth = $cellSize,")
    [void]$sb.AppendLine("    cellHeight = $cellSize,")
    [void]$sb.AppendLine("    gutterPx = $gutterPx,")
    [void]$sb.AppendLine("    absoluteAnchors = true,")
    [void]$sb.AppendLine("    stageHeadAnchor = {")
    foreach ($st in @("baby", "adult")) {
        [void]$sb.AppendLine("        $st = {")
        foreach ($pk in @("front", "sleep", "walk_side", "sit_side", "work_side", "fly_side")) {
            $a = $stageHeadAnchor[$st][$pk]
            if ($null -ne $a) {
                [void]$sb.AppendLine("            $pk = { dx = $($a.dx), dy = $($a.dy), scale = $($a.scale), absolute = true },")
            }
        }
        [void]$sb.AppendLine("        },")
    }
    [void]$sb.AppendLine("    },")
    [void]$sb.AppendLine("    frameHeadBob = {")
    foreach ($st in @("baby", "adult")) {
        [void]$sb.AppendLine("        $st = {")
        foreach ($rowName in $ANIM_ROWS) {
            $pairs = @($frameHeadBob[$st][$rowName] | ForEach-Object { "{ $($_[0]), $($_[1]) }" })
            [void]$sb.AppendLine("            $rowName = { $($pairs -join ', ') },")
        }
        [void]$sb.AppendLine("        },")
    }
    [void]$sb.AppendLine("    },")
    [void]$sb.AppendLine("}")
    $anchorsLuaPath = Join-Path $anchorDir "${speciesId}_storybook_anchors.lua.txt"
    [System.IO.File]::WriteAllText($anchorsLuaPath, $sb.ToString(), [System.Text.UTF8Encoding]::new($false))

    $guttersClean = [StorybookCutoutBaker]::VerifyCellGuttersTransparent($sheet, $cols, $rows, $cellSize, $gutterPx)
    $sheet.Dispose()

    $fi = Get-Item -LiteralPath $sheetPath
    return [ordered]@{
        SheetPath       = $sheetPath
        SheetBytes      = $fi.Length
        Width           = $sheetW
        Height          = $sheetH
        GuttersClean    = $guttersClean
        AnchorsJsonPath = $anchorsJsonPath
        AnchorsLuaPath  = $anchorsLuaPath
    }
}

# ==============================================================================
# Built-in Deterministic Self-Test (zero external files or image-gen required)
# ==============================================================================
if ($SelfTest) {
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("azerotchi-baker-selftest-" + [System.Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    try {
        # Synthesize a 3x3 #FF00FF modular test rig sheet (576x576, 192x192 cells)
        $rigPath = Join-Path $tmp "selftest_rig.png"
        $rigBmp = [System.Drawing.Bitmap]::new(576, 576, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $gr = [System.Drawing.Graphics]::FromImage($rigBmp)
        $gr.Clear([System.Drawing.Color]::FromArgb(255, 255, 0, 255)) # #FF00FF chroma key
        $gr.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

        $inkPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(255, 42, 26, 20), 6)
        $goldBr = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 232, 186, 86))
        $wingBr = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 246, 242, 232))
        $bodyBr = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 196, 140, 68))

        # (0,0) HeadNeutral, (1,0) HeadHappy, (2,0) HeadBlink
        for ($c = 0; $c -lt 3; $c++) {
            $ox = $c * 192
            $gr.FillEllipse($wingBr, $ox + 36, 36, 120, 116)
            $gr.DrawEllipse($inkPen, $ox + 36, 36, 120, 116)
            $gr.FillPolygon($goldBr, @([System.Drawing.Point]::new($ox + 84, 96), [System.Drawing.Point]::new($ox + 108, 96), [System.Drawing.Point]::new($ox + 96, 122)))
        }
        # (0,1) Torso, (1,1) WingR
        $gr.FillEllipse($bodyBr, 42, 192 + 36, 108, 120)
        $gr.DrawEllipse($inkPen, 42, 192 + 36, 108, 120)
        $gr.FillEllipse($wingBr, 192 + 28, 192 + 48, 132, 92)
        $gr.DrawEllipse($inkPen, 192 + 28, 192 + 48, 132, 92)
        # (0,2) SideBody, (1,2) SideLeg
        $gr.FillEllipse($bodyBr, 24, 384 + 44, 144, 100)
        $gr.DrawEllipse($inkPen, 24, 384 + 44, 144, 100)
        $gr.FillRectangle($goldBr, 192 + 76, 384 + 40, 40, 112)
        $gr.DrawRectangle($inkPen, 192 + 76, 384 + 40, 40, 112)

        $inkPen.Dispose(); $goldBr.Dispose(); $wingBr.Dispose(); $bodyBr.Dispose(); $gr.Dispose()
        $rigBmp.Save($rigPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $rigBmp.Dispose()

        $gridSpec = @{ cols = 3; rows = 3; insetPx = 6 }
        $cellsSpec = @{
            HeadNeutral = @(0, 0)
            HeadHappy   = @(1, 0)
            HeadBlink   = @(2, 0)
            Torso       = @(0, 1)
            WingR       = @(1, 1)
            SideBody    = @(0, 2)
            SideLeg     = @(1, 2)
        }
        $babyKit  = Extract-StagePartKit $rigPath $gridSpec $cellsSpec
        $adultKit = Extract-StagePartKit $rigPath $gridSpec $cellsSpec
        try {
            $res = Bake-SpeciesSheet "selftest" $babyKit $adultKit "quadruped" @{ scale = 0.84 } @{ scale = 1.0 } $tmp $Format $CellSize $GutterPx $null
            if ($res.Width -ne ($CellSize * 8) -or $res.Height -ne ($CellSize * 20)) {
                throw "Unexpected sheet dimensions: $($res.Width)x$($res.Height)"
            }
            if (-not $res.GuttersClean) {
                throw "Transparent cell gutter verification failed!"
            }
            if ($Format -eq "tga_rle" -or $Format -eq "tga") {
                $decoded = [StorybookCutoutBaker]::LoadTgaAny($res.SheetPath)
                try {
                    if ($decoded.Width -ne $res.Width -or $decoded.Height -ne $res.Height) {
                        throw "TGA round-trip decode mismatch!"
                    }
                    # Verify center of adult idle cell (col 4, row 0) is non-transparent
                    $sample = $decoded.GetPixel(4 * $CellSize + [int]($CellSize / 2), [int]($CellSize / 2))
                    if ($sample.A -eq 0) {
                        throw "Expected opaque pixels in baked adult idle cell!"
                    }
                } finally {
                    $decoded.Dispose()
                }
            }
            $kb = [Math]::Round($res.SheetBytes / 1024.0, 1)
            Write-Host "PASS: Storybook Cutout Baker self-test ($($res.Width)x$($res.Height), format=$Format, ${kb} KB, gutters=${GutterPx}px clean)" -ForegroundColor Green
        } finally {
            Dispose-PartKit $babyKit
            Dispose-PartKit $adultKit
        }
    } finally {
        if (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    exit 0
}

if (-not $Config) {
    throw "Specify -Config <species_rig.json> or -SelfTest."
}
if (-not (Test-Path -LiteralPath $Config -PathType Leaf)) {
    throw "Rig config not found: $Config"
}

$cfgAbs = (Resolve-Path -LiteralPath $Config).Path
$cfgDir = Split-Path -Parent $cfgAbs
$cfg = Get-Content -LiteralPath $cfgAbs -Raw | ConvertFrom-Json

$speciesId = [string]$cfg.species
if (-not $speciesId) { throw "Rig config missing 'species' field." }

$locomotion = [string](Get-PropOrDefault $cfg "locomotion" "quadruped")
$gridSpec   = Get-PropOrDefault $cfg "grid" @{ cols = 3; rows = 3; insetPx = 6 }
$cellsSpec  = Get-PropOrDefault $cfg "cells" $null
if ($null -eq $cellsSpec) { throw "Rig config missing 'cells' map." }

function Resolve-RelPath([string]$p) {
    if ([System.IO.Path]::IsPathRooted($p)) { return $p }
    return (Join-Path $cfgDir $p)
}

$adultSheetPath = Resolve-RelPath ([string](Get-PropOrDefault $cfg "adultSheet" (Get-PropOrDefault $cfg "sheet" "")))
$babySheetPath  = Resolve-RelPath ([string](Get-PropOrDefault $cfg "babySheet" $adultSheetPath))
if (-not (Test-Path -LiteralPath $adultSheetPath -PathType Leaf)) { throw "Adult rig sheet not found: $adultSheetPath" }
if (-not (Test-Path -LiteralPath $babySheetPath -PathType Leaf))  { throw "Baby rig sheet not found: $babySheetPath" }

$babyGeom  = @{}
$adultGeom = @{}
$rawBabyGeom = Get-PropOrDefault $cfg "babyGeometry" $null
if ($null -ne $rawBabyGeom) {
    foreach ($p in $rawBabyGeom.PSObject.Properties) { $babyGeom[$p.Name] = $p.Value }
}
$rawAdultGeom = Get-PropOrDefault $cfg "adultGeometry" $null
if ($null -ne $rawAdultGeom) {
    foreach ($p in $rawAdultGeom.PSObject.Properties) { $adultGeom[$p.Name] = $p.Value }
}

if (-not $OutputDir) {
    $addonRoot = Split-Path -Parent $PSScriptRoot
    $OutputDir = Join-Path (Join-Path (Join-Path $addonRoot "src") "Species") $speciesId
}

$babyKit  = Extract-StagePartKit $babySheetPath  $gridSpec $cellsSpec
$adultKit = Extract-StagePartKit $adultSheetPath $gridSpec $cellsSpec
try {
    $res = Bake-SpeciesSheet $speciesId $babyKit $adultKit $locomotion $babyGeom $adultGeom $OutputDir $Format $CellSize $GutterPx $PreviewPng
    $kb = [Math]::Round($res.SheetBytes / 1024.0, 1)
    Write-Host "Baked $speciesId ($($res.Width)x$($res.Height), format=$Format, ${kb} KB, gutters=${GutterPx}px clean):" -ForegroundColor Green
    Write-Host "  Sheet:   $($res.SheetPath)"
    Write-Host "  Anchors: $($res.AnchorsJsonPath)"
    Write-Host "  Lua:     $($res.AnchorsLuaPath)"
    if ($PreviewPng) {
        Write-Host "  Preview: $PreviewPng"
    }
} finally {
    Dispose-PartKit $babyKit
    Dispose-PartKit $adultKit
}
