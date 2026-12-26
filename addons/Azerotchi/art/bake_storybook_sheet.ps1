<#
.SYNOPSIS
    Deterministic 20-Row 2D Cutout Sprite Sheet Baker for Azerotchi Storybook Art (#461).
.DESCRIPTION
    Takes a species' modular #FF00FF chroma-keyed cutout part sheet(s) (front head expressions,
    torso, wings, side body, side leg, optional back body), extracts clean alpha-trimmed parts
    with defringing + connected-component speckle removal, poses all 20 Azerotchi animation rows
    across Baby (cols 0..3) and Adult (cols 4..7) into an 8x20 sprite sheet with bleed-free
    transparent cell gutters, encodes the sheet as RLE Type-10 .tga (or uncompressed .tga / .png),
    and emits exact per-stage, per-pose, per-frame rig sockets (`crown`, `eyes`, `neck`, `hull`)
    as normalized [-0.5, +0.5] sprite coordinates (Y-up, relative to the sampled cell center) into
    a generated `src/Species/<species>/StorybookRig.lua` consumed by `ns.Paperdoll` (#469).
.PARAMETER Config
    Path to a species rig JSON manifest describing the species id, source part sheet(s),
    grid layout, part cell indices, locomotion style ("quadruped" | "biped" | "hover"),
    and optional stage geometry overrides.
.PARAMETER OutputDir
    Output directory for the baked sprite sheet and generated StorybookRig.lua.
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
.PARAMETER SocketPreviewPng
    Optional output path for a contact-sheet PNG with every baked rig socket drawn as a
    colored marker (crown = gold, eyes = cyan, neck = magenta, hull = green) for rig QA.
.PARAMETER RigOnly
    Re-poses every cell to recompute rig sockets and regenerates StorybookRig.lua / the rig
    JSON without rewriting the sprite sheet texture.
.PARAMETER Verify
    Runs art/verify_storybook_qa.ps1 -Species <id> -SkipGlobalAtlases -StrictWarnings immediately
    after baking to fail fast on any gutter clip, detached limb, chroma bleed, or socket miss.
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
    [string]$SocketPreviewPng,
    [switch]$RigOnly,
    [switch]$Verify,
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
        // True #FF00FF chroma-key background (and its warm/orange edge blends where R >= B)
        // always has suppressed G; capping (B - R) <= 52 protects cool blue-violet arcane portals
        // (where B >> R) while still stripping warm fire/gold edge glows against #FF00FF cleanly.
        return r > 135 && b > 135 && g < 120 && (b - r) <= 52 && (r - g) > 50 && (b - g) > 50;
    }

    private static bool IsPureChromaSeed(byte r, byte g, byte b)
    {
        // Unmistakable hot #FF00FF chroma-key pixels used to seed enclosed interior holes
        // (padlock shackles, halos, goggle/crown loops, mug handles, wooden rack & iron cage crevices)
        // while |R - B| <= 28 protects cool blue-violet arcane crystals/portals (where B >> R).
        return r >= 208 && b >= 208 && g <= 58 && Math.Abs(r - b) <= 28;
    }

    /// <summary>
    /// Extracts a single cell from a #FF00FF chroma-keyed modular part sheet using
    /// border + interior-hole flood-fill, 2-pass border-only halo defringing, multi-part
    /// foreground component filtering, and tight alpha-trimmed bounding-box cropping.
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

        // Also seed enclosed pure #FF00FF chroma-key holes (inside halos, padlocks, mug handles, rings)
        for (int y = 1; y < ch - 1; y++)
        {
            int rowOff = y * bd.Stride;
            for (int x = 1; x < cw - 1; x++)
            {
                int p = y * cw + x;
                if (visited[p]) continue;
                int idx = rowOff + x * 4;
                if (IsPureChromaSeed(buf[idx + 2], buf[idx + 1], buf[idx]))
                {
                    visited[p] = true;
                    q.Enqueue(p);
                }
            }
        }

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

        // 2-pass chroma defringe strictly along transparent borders (never punches holes inside purple/arcane art)
        for (int pass = 0; pass < 2; pass++)
        {
            byte[] snap = (byte[])buf.Clone();
            for (int y = 0; y < ch; y++)
            {
                for (int x = 0; x < cw; x++)
                {
                    int idx = y * bd.Stride + x * 4;
                    byte b = snap[idx], g = snap[idx + 1], r = snap[idx + 2], a = snap[idx + 3];
                    if (a == 0) continue;
                    bool nearTrans = false;
                    for (int d = 0; d < 4; d++)
                    {
                        int nx = x + dx[d], ny = y + dy[d];
                        if (nx >= 0 && nx < cw && ny >= 0 && ny < ch)
                        {
                            if (snap[ny * bd.Stride + nx * 4 + 3] == 0) { nearTrans = true; break; }
                        }
                    }
                    if (!nearTrans) continue;
                    if (pass == 0 && r > 150 && b > 150 && g < 98 && (b - r) <= 52 && (r - g) > 60 && (b - g) > 60)
                    {
                        buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                    }
                    else if (pass == 1 && r > 100 && b > 100 && g < 110 && (b - r) <= 60 && (r - g) > 28 && (b - g) > 28)
                    {
                        buf[idx + 2] = (byte)((r + g) / 2);
                        buf[idx]     = (byte)((b + g) / 2);
                        buf[idx + 3] = (byte)(a * 0.45);
                    }
                }
            }
        }

        // Retain significant foreground components (filters out tiny stray border specks while preserving multi-part icons like !, Zzz, confetti, laurel wreaths)
        int[] compId = new int[cw * ch];
        var compCounts = new List<int> { 0 };
        int nextComp = 0;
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
                compCounts.Add(count);
                if (count > bestCount)
                {
                    bestCount = count;
                }
            }
        }

        int minKeep = Math.Max(35, (int)(bestCount * 0.03));
        int minX = cw, minY = ch, maxX = 0, maxY = 0;
        for (int y = 0; y < ch; y++)
        {
            for (int x = 0; x < cw; x++)
            {
                int p = y * cw + x;
                int cid = compId[p];
                int idx = y * bd.Stride + x * 4;
                if (cid == 0 || compCounts[cid] < minKeep)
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

    /// <summary>
    /// Returns the horizontal alpha centroid (normalized 0..1) of the top portion of a part
    /// (default top 35%), so BackBody silhouettes with asymmetric tails still center head/spine
    /// sockets on the actual skull instead of the trimmed bounding box (#469).
    /// </summary>
    public static float MeasureTopBandCenterX(Bitmap part, float maxYFrac = 0.35f)
    {
        if (part == null || part.Width <= 0 || part.Height <= 0) return 0.5f;
        int w = part.Width, h = part.Height;
        int maxY = Math.Max(1, (int)Math.Round(h * maxYFrac));
        var bd = part.LockBits(new Rectangle(0, 0, w, maxY), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] buf = new byte[bd.Stride * maxY];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);
        part.UnlockBits(bd);
        double sumX = 0;
        long count = 0;
        for (int y = 0; y < maxY; y++)
        {
            int rowOff = y * bd.Stride;
            for (int x = 0; x < w; x++)
            {
                if (buf[rowOff + x * 4 + 3] > 128) { sumX += x; count++; }
            }
        }
        return count > 0 ? (float)((sumX / count) / w) : 0.5f;
    }

    /// <summary>
    /// Measures the normalized horizontal centroid [0..1] of opaque pixels in the bottom
    /// <paramref name="bottomFrac"/> band of a cutout part. Used to center front-facing Torso
    /// sprites on their ground-contact paws/feet rather than the trimmed bounding box when a
    /// curled tail widens one side, keeping heads aligned directly over the chest.
    /// </summary>
    public static float MeasureBottomBandCenterX(Bitmap part, float bottomFrac = 0.28f)
    {
        if (part == null || part.Width <= 0 || part.Height <= 0) return 0.5f;
        int w = part.Width, h = part.Height;
        int bandH = Math.Max(1, (int)Math.Round(h * bottomFrac));
        int startY = Math.Max(0, h - bandH);
        var bd = part.LockBits(new Rectangle(0, startY, w, h - startY), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        int rows = h - startY;
        byte[] buf = new byte[bd.Stride * rows];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);
        part.UnlockBits(bd);
        double sumX = 0;
        long count = 0;
        for (int y = 0; y < rows; y++)
        {
            int rowOff = y * bd.Stride;
            for (int x = 0; x < w; x++)
            {
                if (buf[rowOff + x * 4 + 3] > 128) { sumX += x; count++; }
            }
        }
        if (count <= 0) return 0.5f;
        float norm = (float)((sumX / count) / w);
        return Math.Max(0.38f, Math.Min(0.62f, norm));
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
        if ($kit.ContainsKey("WingR")) {
            $kit["WingRFar"] = [StorybookCutoutBaker]::TintPart($kit["WingR"], 0.80, 0.80, 0.84, 1.0)
        }
        if ($kit.ContainsKey("BackBody")) {
            $kit["BackBodyHeadNormX"] = [double][StorybookCutoutBaker]::MeasureTopBandCenterX($kit["BackBody"], 0.32)
        }
        if ($kit.ContainsKey("Torso")) {
            $kit["TorsoFeetNormX"] = [double][StorybookCutoutBaker]::MeasureBottomBandCenterX($kit["Torso"], 0.28)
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
    Draws one 128x128 cell for (stage, animRow, frameIndex 0..3) and returns the exact rig
    socket world points (crown, eyes, neck, hull) in cell-pixel coordinates (Y-down, origin top-left).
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
    # Rig sockets (#469): eye line above the head pivot, neck/collar drop below it, and the hull
    # (ground/water contact) lift above the feet, all in 128px adult cell units before stage scale.
    $eyesH    = [float](Get-PropOrDefault $geom "eyesOffsetY" 18.0) * $s
    $neckDrop = [float](Get-PropOrDefault $geom "neckDropY" 13.0) * $s
    $hullLift = [float](Get-PropOrDefault $geom "hullLiftY" 10.0) * $s

    $crownX = $cx
    $crownY = $footY - $neckY - $crownH

    # Rotates a Y-down cell point clockwise (GDI+ RotateTransform convention) around a pivot.
    $rotatePt = {
        param([double]$px, [double]$py, [double]$pivX, [double]$pivY, [double]$deg)
        $r = $deg * [Math]::PI / 180.0
        $c = [Math]::Cos($r)
        $sn = [Math]::Sin($r)
        $lx = $px - $pivX
        $ly = $py - $pivY
        return @(($pivX + $lx * $c - $ly * $sn), ($pivY + $lx * $sn + $ly * $c))
    }

    # Helper to draw front-facing rig and compute exact rig socket points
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
        $rotPivotY = $fy - 28.0 * $s

        $st = $g.Save()
        if ([Math]::Abs($bodyAngleDeg) -gt 0.01) {
            $g.TranslateTransform($bx, $rotPivotY)
            $g.RotateTransform($bodyAngleDeg)
            $g.TranslateTransform(-$bx, -$rotPivotY)
        }

        if ($kit.ContainsKey("WingR")) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["WingR"], $bx - 12.0 * $s, $fy - 30.0 * $s, $wingW, $wingH, 0.10, 0.78,  $wingDeg, 1.0, 1.0, $true)
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["WingR"], $bx + 12.0 * $s, $fy - 30.0 * $s, $wingW, $wingH, 0.10, 0.78, -$wingDeg, 1.0, 1.0, $false)
        }

        if ($isBack -and $kit.ContainsKey("BackBody")) {
            $backW = [float](Get-PropOrDefault $geom "backBodyW" ($torsoW / $s * 1.15)) * $s
            $backH = $torsoH + $headH * 0.55
            # BackBody is a single combined torso+head silhouette whose trimmed bounding box may be
            # wider on one side because of a curled tail. Pivot horizontally on the top-32% skull
            # centroid (or backCenterNormX override) so BOTH the drawn spine/head AND all 4 back sockets
            # align dead-center at bx between the symmetric left/right wings (#469).
            $defaultBackCx = if ($kit.ContainsKey("BackBodyHeadNormX")) { [double]$kit["BackBodyHeadNormX"] } else { 0.50 }
            $backCx = [double](Get-PropOrDefault $geom "backCenterNormX" $defaultBackCx)
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["BackBody"], $bx, $fy, $backW, $backH, [float]$backCx, 0.96, 0.0, $sqX, $sqY, $false)
            $g.Restore($st)
            $backX = [double]$bx
            $backTopY = $fy - 0.96 * $backH * $sqY
            $backSpan = $backH * $sqY
            $pts = @{
                crown = @($backX, [double]($backTopY + [double](Get-PropOrDefault $geom "backCrownNormY" 0.24) * $backSpan))
                eyes  = @($backX, [double]($backTopY + [double](Get-PropOrDefault $geom "backEyesNormY"  0.35) * $backSpan))
                neck  = @($backX, [double]($backTopY + [double](Get-PropOrDefault $geom "backNeckNormY"  0.53) * $backSpan))
                hull  = @($backX, [double]($backTopY + [double](Get-PropOrDefault $geom "backHullNormY"  0.84) * $backSpan))
            }
            if ([Math]::Abs($bodyAngleDeg) -gt 0.01) {
                foreach ($k in @("crown", "eyes", "neck", "hull")) {
                    $pts[$k] = & $rotatePt $pts[$k][0] $pts[$k][1] $bx $rotPivotY $bodyAngleDeg
                }
            }
            return $pts
        }

        if ($kit.ContainsKey("Torso")) {
            $defaultTorsoPivX = if ($kit.ContainsKey("TorsoFeetNormX")) { [double]$kit["TorsoFeetNormX"] } else { 0.48 }
            $torsoPivX = [float](Get-PropOrDefault $geom "torsoPivotX" $defaultTorsoPivX)
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["Torso"], $bx, $fy, $torsoW, $torsoH, $torsoPivX, 0.96, 0.0, $sqX, $sqY, $false)
        }
        $hx = $bx + $lookX * $s
        $hy = $fy - $neckY * $sqY
        $hPart = if ($kit.ContainsKey($headKey)) { $kit[$headKey] } else { $kit["HeadNeutral"] }
        $drawHW = $headW
        if ($headKey -eq "HeadScared" -and $null -ne $hPart -and $kit.ContainsKey("HeadNeutral") -and $kit["HeadNeutral"].Width -gt 0) {
            # Preserve skull width when startled ears splay wider than HeadNeutral's trimmed bounding box
            $wRatio = [Math]::Min(1.24, [Math]::Max(1.0, [double]$hPart.Width / [double]$kit["HeadNeutral"].Width))
            $drawHW = [float]($headW * $wRatio)
        }
        if ($isBack -and $null -ne $hPart) {
            $darkHead = [StorybookCutoutBaker]::TintPart($hPart, 0.86, 0.84, 0.82, 1.0)
            [StorybookCutoutBaker]::DrawCutoutPart($g, $darkHead, $hx, $hy, $drawHW, $headH, 0.50, 0.78, $headTiltDeg, 1.0, 1.0, $false)
            $darkHead.Dispose()
        } elseif ($null -ne $hPart) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $hPart, $hx, $hy, $drawHW, $headH, 0.50, 0.78, $headTiltDeg, 1.0, 1.0, $false)
        }
        $g.Restore($st)

        # Head-local sockets rotate with the head tilt around the head pivot (hx, hy), then the
        # whole rig rotates with the body (death topple) around the torso pivot.
        $hr = $headTiltDeg * [Math]::PI / 180.0
        $sinH = [Math]::Sin($hr)
        $cosH = [Math]::Cos($hr)
        $pts = @{
            crown = @(($hx + $sinH * $crownH), ($hy - $cosH * $crownH))
            eyes  = @(($hx + $sinH * $eyesH), ($hy - $cosH * $eyesH))
            neck  = @(($hx - $sinH * $neckDrop), ($hy + $cosH * $neckDrop))
            hull  = @([double]$bx, [double]($fy - $hullLift))
        }
        if ([Math]::Abs($bodyAngleDeg) -gt 0.01) {
            foreach ($k in @("crown", "eyes", "neck", "hull")) {
                $pts[$k] = & $rotatePt $pts[$k][0] $pts[$k][1] $bx $rotPivotY $bodyAngleDeg
            }
        }
        return $pts
    }

    # Helper to draw right-facing side-profile rig
    $drawSide = {
        param(
            [float]$bodyOffY,
            [float]$pitchDeg,
            [float]$legAng1, [float]$legAng2,
            [float]$lift1, [float]$lift2,
            [float]$wingDeg,
            [bool]$seated = $false,
            [bool]$flying = $false,
            [float]$farWingDeg = 0.0,
            [float]$wingScaleY = 1.0,
            # Optional independent per-leg poses for a 4-beat quadruped walk (keys farRear, farFront,
            # nearRear, nearFront -> @(angleDeg, liftPx)). Overrides the paired diagonal legAng1/legAng2.
            [hashtable]$legs4 = $null
        )
        # In flight, draw a shaded far wing behind the torso so both wings read clearly in side profile
        $sideWingShiftX = [float](Get-PropOrDefault $geom "sideWingShiftX" 0.0)
        if ($flying -and $kit.ContainsKey("WingRFar")) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["WingRFar"], $cx + (7.5 + $sideWingShiftX) * $s, $footY - 46.0 * $s + $bodyOffY * $s, $wingW * 1.06, $wingH * 1.04, 0.10, 0.78, $farWingDeg, 1.0, $wingScaleY, $true)
        }

        $hipY = $footY - 24.0 * $s + $bodyOffY * $s
        $nearRearAng  = if ($flying) { $legAng1 } else { $legAng2 }
        $nearRearLift = if ($flying) { $lift1   } else { $lift2   }
        $nearFrntAng  = if ($flying) { $legAng2 } else { $legAng1 }
        $nearFrntLift = if ($flying) { $lift2   } else { $lift1   }
        $farRearAng = $legAng1; $farRearLift = $lift1
        $farFrntAng = $legAng2; $farFrntLift = $lift2
        if ($null -ne $legs4) {
            $farRearAng   = [float]$legs4.farRear[0];   $farRearLift  = [float]$legs4.farRear[1]
            $farFrntAng   = [float]$legs4.farFront[0];  $farFrntLift  = [float]$legs4.farFront[1]
            $nearRearAng  = [float]$legs4.nearRear[0];  $nearRearLift = [float]$legs4.nearRear[1]
            $nearFrntAng  = [float]$legs4.nearFront[0]; $nearFrntLift = [float]$legs4.nearFront[1]
        }
        $bipedHipX = [float](Get-PropOrDefault $geom "bipedHipOffsetX" -3.0)
        if ($kit.ContainsKey("SideLeg")) {
            if ($seated) {
                $sitHipY = $hipY - 3.0 * $s
                if ($locomotion -eq "quadruped") {
                    # Cozy seated far legs: hind haunch tucked forward, front paw extended slightly forward
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx - 14.0 * $s, $sitHipY, $legW, $legH * 0.88, 0.48, 0.20, -56.0, 1.0, 1.0, $false)
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx + 14.0 * $s, $sitHipY, $legW, $legH * 0.88, 0.48, 0.20, -34.0, 1.0, 1.0, $false)
                } elseif ($locomotion -eq "biped") {
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx + ($bipedHipX + 2.0) * $s, $sitHipY, $legW, $legH * 0.88, 0.48, 0.20, -54.0, 1.0, 1.0, $false)
                }
            } else {
                if ($locomotion -eq "quadruped") {
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx - 18.0 * $s, $hipY - $farRearLift * $s, $legW, $legH, 0.48, 0.20, -$farRearAng, 1.0, 1.0, $false)
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx + 12.0 * $s, $hipY - $farFrntLift * $s, $legW, $legH, 0.48, 0.20, -$farFrntAng, 1.0, 1.0, $false)
                } elseif ($locomotion -eq "biped") {
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLegFar"], $cx + ($bipedHipX + 1.0) * $s, $hipY - $lift1 * $s, $legW, $legH, 0.48, 0.20, -$legAng1, 1.0, 1.0, $false)
                }
            }
        }

        $sideBodyX = [float](Get-PropOrDefault $geom "sideBodyOffsetX" -3.0)
        $sideBodyY = [float](Get-PropOrDefault $geom "sideBodyOffsetY" -47.0)
        $bodyY = $footY + $sideBodyY * $s + $bodyOffY * $s
        if ($kit.ContainsKey("SideBody")) {
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideBody"], $cx + $sideBodyX * $s, $bodyY, $sideBW, $sideBH, 0.50, 0.56, $pitchDeg, 1.0, 1.0, $false)
        }

        if ($kit.ContainsKey("SideLeg")) {
            if ($seated) {
                $sitHipY = $hipY - 3.0 * $s
                if ($locomotion -eq "quadruped") {
                    # Cozy seated near legs resting on the ground toward the campfire
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx - 18.0 * $s, $sitHipY, $legW, $legH * 0.88, 0.48, 0.20, -52.0, 1.0, 1.0, $false)
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx + 10.0 * $s, $sitHipY, $legW, $legH * 0.88, 0.48, 0.20, -30.0, 1.0, 1.0, $false)
                } elseif ($locomotion -eq "biped") {
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx + ($bipedHipX - 1.0) * $s, $sitHipY, $legW, $legH * 0.88, 0.48, 0.20, -48.0, 1.0, 1.0, $false)
                }
            } else {
                if ($locomotion -eq "quadruped") {
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx - 22.0 * $s, $hipY - $nearRearLift * $s, $legW, $legH, 0.48, 0.20, -$nearRearAng, 1.0, 1.0, $false)
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx + 8.0 * $s,  $hipY - $nearFrntLift * $s, $legW, $legH, 0.48, 0.20, -$nearFrntAng, 1.0, 1.0, $false)
                } elseif ($locomotion -eq "biped") {
                    [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["SideLeg"], $cx + ($bipedHipX - 1.0) * $s, $hipY - $lift2 * $s, $legW, $legH, 0.48, 0.20, -$legAng2, 1.0, 1.0, $false)
                }
            }
        }

        if ($kit.ContainsKey("WingR")) {
            $wMulW = if ($flying) { 1.02 } else { 0.84 }
            $wMulH = if ($flying) { 1.00 } else { 0.82 }
            $wXOff = $(if ($flying) { 5.5 } else { 4.0 }) + $sideWingShiftX
            $wYOff = if ($flying) { 43.0 } else { 40.0 }
            [StorybookCutoutBaker]::DrawCutoutPart($g, $kit["WingR"], $cx + $wXOff * $s, $footY - $wYOff * $s + $bodyOffY * $s, $wingW * $wMulW, $wingH * $wMulH, 0.10, 0.78, $wingDeg, 1.0, $wingScaleY, $true)
        }

        # Scale each local socket offset with configured SideBody dimensions and rotate around SideBody's pivot
        $pivX = $cx + $sideBodyX * $s
        $pivY = $bodyY
        $rad = $pitchDeg * [Math]::PI / 180.0
        $cosP = [Math]::Cos($rad)
        $sinP = [Math]::Sin($rad)
        $sideNorm = @{
            crown = @([double](Get-PropOrDefault $geom "sideCrownNormX" 0.21), [double](Get-PropOrDefault $geom "sideCrownNormY" -0.47))
            eyes  = @([double](Get-PropOrDefault $geom "sideEyesNormX" 0.30), [double](Get-PropOrDefault $geom "sideEyesNormY" -0.33))
            neck  = @([double](Get-PropOrDefault $geom "sideNeckNormX" 0.21), [double](Get-PropOrDefault $geom "sideNeckNormY" 0.12))
            hull  = @([double](Get-PropOrDefault $geom "sideHullNormX" 0.00), [double](Get-PropOrDefault $geom "sideHullNormY" 0.40))
        }
        $pts = @{}
        foreach ($k in @("crown", "eyes", "neck", "hull")) {
            $lx = $sideNorm[$k][0] * $sideBW
            $ly = $sideNorm[$k][1] * $sideBH
            $pts[$k] = @(($pivX + $lx * $cosP - $ly * $sinP), ($pivY + $lx * $sinP + $ly * $cosP))
        }
        return $pts
    }

    $pt = @{
        crown = @([double]$crownX, [double]$crownY)
        eyes  = @([double]$crownX, [double]($crownY + $crownH - $eyesH))
        neck  = @([double]$crownX, [double]($crownY + $crownH + $neckDrop))
        hull  = @([double]$crownX, [double]($footY - $hullLift))
    }
    switch ($animRow) {
        "idle" {
            $bob = @(0.0, -2.5, -2.5, 0.0)[$f]
            $wg  = @(2.0,  6.0,  5.0, 2.0)[$f]
            $sqY = @(1.0, 1.03, 1.02, 1.0)[$f]
            $pt = & $drawFront "HeadNeutral" 0.0 $bob 0.0 0.0 0.0 $wg 1.0 $sqY
        }
        "happy" {
            $hop = @(0.0, 5.0, 8.5, 4.0)[$f]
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
            # Resting nap pose: torso squashes gently onto its paws inside the 128px cell without clipping the bottom gutter
            $dy  = @(0.5, 1.0, 2.0, 1.5)[$f]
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
            $legs4 = $null
            if ($locomotion -eq "hover") {
                # Smooth 4-beat elemental hover glide (distinct altitude & forward pitch on all 4 frames)
                $bob = [float](@( -1.5, -5.0, -3.0,  1.0)[$f])
                $pch = [float](@(  2.0,  5.0,  2.5, -1.5)[$f])
            } elseif ($locomotion -eq "quadruped" -and [string](Get-PropOrDefault $geom "walkGait" "trot") -eq "walk4") {
                # 4-beat lateral-sequence walk (#461): far hind -> far fore -> near hind -> near fore, each leg a
                # quarter-cycle apart so exactly one paw is lifted per frame instead of diagonal pairs (trot).
                $legPose = {
                    param([double]$off)
                    $p = $phase + $off
                    return @([float]([Math]::Sin($p) * 25.0), [float]([Math]::Max(0.0, -[Math]::Cos($p)) * 3.8))
                }
                $legs4 = @{
                    farRear   = & $legPose 0.0
                    farFront  = & $legPose ([Math]::PI * 0.5)
                    nearRear  = & $legPose ([Math]::PI)
                    nearFront = & $legPose ([Math]::PI * 1.5)
                }
                # Gentler, steadier body bob: one supporting paw changes per beat instead of two
                $bob = [float](-[Math]::Abs([Math]::Sin($phase * 2.0)) * 2.0)
            }
            $pt = & $drawSide $bob $pch $a1 $a2 $l1 $l2 $wf $false $false 0.0 1.0 $legs4
        }
        "sit_side" {
            $by = @(10.0, 10.5, 11.5, 10.5)[$f]
            $pt = & $drawSide $by -2.0 0.0 0.0 0.0 0.0 6.0 $true
        }
        "fly_side" {
            # Expressive 4-frame soaring wingbeat: dual wings sweeping high -> downstroke -> low -> recovery,
            # keeping hindquarters/tail visible behind the wing root and headroom above the crown for tall hats.
            $by    = @( -7.0, -11.5, -14.5, -10.0)[$f]
            $pch   = @(  3.0,  -3.0,  -6.0,  -1.5)[$f]
            $wf    = @( 46.0,   8.0, -34.0,  16.0)[$f]
            $wfFar = @( 56.0,  20.0, -18.0,  28.0)[$f]
            $wScY  = @( 1.04,  0.94,  1.04,  0.96)[$f]
            $hind  = @(-64.0, -60.0, -56.0, -62.0)[$f]
            $front = @(-48.0, -44.0, -40.0, -46.0)[$f]
            $pt = & $drawSide $by $pch $hind $front 9.0 7.0 $wf $false $true $wfFar $wScY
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
            $ang = @(0.0, 26.0, 54.0, 68.0)[$f]
            $dx  = @(0.0, -4.0, -8.0, -10.0)[$f]
            $dy  = @(0.0, -1.0, -6.0, -13.0)[$f]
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
            return @{ Bitmap = $spiritBmp; Sockets = $pt }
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
    return @{ Bitmap = $bmp; Sockets = $pt }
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
    [string]$previewPngPath,
    [string]$socketPreviewPath = "",
    [bool]$rigOnly = $false,
    [string]$rigLuaDir = ""
) {
    $cols = 8
    $rows = $ANIM_ROWS.Count # 20
    $sheetW = $cols * $cellSize
    $sheetH = $rows * $cellSize

    $sheet = [System.Drawing.Bitmap]::new($sheetW, $sheetH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gs = [System.Drawing.Graphics]::FromImage($sheet)
    $gs.Clear([System.Drawing.Color]::Transparent)
    $gs.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy

    # Rig sockets (#469) are normalized against the sampled UV window (cell minus the gutters the
    # runtime insets), centered on the cell, Y-up, so `ns.Paperdoll` can scale them linearly to any
    # rendered sprite size: px = norm * spriteSizePx.
    $SOCKET_IDS = @("crown", "eyes", "neck", "hull")
    $sampleSize = [double]($cellSize - 2 * $gutterPx)
    $half = [double]$cellSize * 0.5
    $toNorm = {
        param($pt)
        return @(
            [Math]::Round(([double]$pt[0] - $half) / $sampleSize, 4),
            [Math]::Round(($half - [double]$pt[1]) / $sampleSize, 4)
        )
    }
    # Scale Baby wearables proportionally to Baby vs Adult rendered head width (chibi babies have ~92% head width on ~86% bodies)
    $bSc0 = [double](Get-PropOrDefault $babyGeom  "scale" 0.84)
    $aSc0 = [double](Get-PropOrDefault $adultGeom "scale" 1.0)
    $bHW0 = [double](Get-PropOrDefault $babyGeom  "headW" 54.0) * $bSc0
    $aHW0 = [double](Get-PropOrDefault $adultGeom "headW" 54.0) * $aSc0
    $defaultBabyWearScale = if ($aHW0 -gt 1.0) { [Math]::Round([Math]::Min(0.95, [Math]::Max(0.78, $bHW0 / $aHW0)), 4) } else { 0.85 }
    $babyWearScale = [Math]::Round([double](Get-PropOrDefault $babyGeom "wearScale" $defaultBabyWearScale), 4)
    $stageScale = [ordered]@{ baby = $babyWearScale; adult = 1.0 }
    $sockets = [ordered]@{
        baby  = [ordered]@{}
        adult = [ordered]@{}
    }
    # Raw cell-px socket points for the optional QA marker preview
    $rawSockets = @{}

    foreach ($stage in @("baby", "adult")) {
        $colBase = if ($stage -eq "adult") { 4 } else { 0 }
        $kit  = if ($stage -eq "adult") { $adultKit } else { $babyKit }
        $geom = if ($stage -eq "adult") { $adultGeom } else { $babyGeom }

        for ($r = 0; $r -lt $rows; $r++) {
            $animRow = $ANIM_ROWS[$r]
            $rowFrames = @()
            for ($f = 0; $f -lt 4; $f++) {
                $res = Render-CutoutCell $kit $stage $animRow $f $cellSize $gutterPx $locomotion $geom
                $cellBmp = $res.Bitmap
                $gs.DrawImage($cellBmp, ($colBase + $f) * $cellSize, $r * $cellSize, $cellSize, $cellSize)
                $cellBmp.Dispose()

                $frame = [ordered]@{}
                foreach ($sid in $SOCKET_IDS) {
                    $frame[$sid] = & $toNorm $res.Sockets[$sid]
                    $rawSockets["$($colBase + $f),$r,$sid"] = $res.Sockets[$sid]
                }
                $rowFrames += ,$frame
            }
            $sockets[$stage][$animRow] = $rowFrames
        }
    }

    $gs.Dispose()

    if (-not (Test-Path -LiteralPath $outDir)) {
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    }

    $ext = if ($format -eq "png") { "png" } else { "tga" }
    $sheetPath = Join-Path $outDir ("sprite_storybook." + $ext)
    if ($rigOnly) {
        # Sockets only: leave the shipped sprite sheet texture untouched
    } elseif ($format -eq "tga_rle") {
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

    if ($socketPreviewPath) {
        $spDir = Split-Path -Parent $socketPreviewPath
        if ($spDir -and -not (Test-Path -LiteralPath $spDir)) {
            New-Item -ItemType Directory -Path $spDir -Force | Out-Null
        }
        $sp = [System.Drawing.Bitmap]::new($sheetW, $sheetH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $gsp = [System.Drawing.Graphics]::FromImage($sp)
        $gsp.Clear([System.Drawing.Color]::FromArgb(255, 40, 44, 56))
        $gsp.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $gsp.DrawImage($sheet, 0, 0, $sheetW, $sheetH)
        $markerColors = @{
            crown = [System.Drawing.Color]::FromArgb(255, 255, 204, 64)
            eyes  = [System.Drawing.Color]::FromArgb(255, 64, 224, 255)
            neck  = [System.Drawing.Color]::FromArgb(255, 255, 72, 200)
            hull  = [System.Drawing.Color]::FromArgb(255, 96, 240, 96)
        }
        $outline = [System.Drawing.Pen]::new([System.Drawing.Color]::Black, 1.5)
        foreach ($key in $rawSockets.Keys) {
            $parts = $key.Split(",")
            $c = [int]$parts[0]; $r = [int]$parts[1]; $sid = $parts[2]
            $p = $rawSockets[$key]
            $mx = [float]($c * $cellSize + [double]$p[0])
            $my = [float]($r * $cellSize + [double]$p[1])
            $br = [System.Drawing.SolidBrush]::new($markerColors[$sid])
            $gsp.FillEllipse($br, $mx - 3.5, $my - 3.5, 7, 7)
            $gsp.DrawEllipse($outline, $mx - 3.5, $my - 3.5, 7, 7)
            $br.Dispose()
        }
        $outline.Dispose(); $gsp.Dispose()
        $sp.Save($socketPreviewPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $sp.Dispose()
    }

    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $fmtNum = { param([double]$v) return $v.ToString("0.0000", $inv) }

    $rigObj = [ordered]@{
        species    = $speciesId
        texture    = "Interface\\AddOns\\Azerotchi\\Species\\$speciesId\\sprite_storybook.$ext"
        cols       = $cols
        rows       = $rows
        cellWidth  = $cellSize
        cellHeight = $cellSize
        gutterPx   = $gutterPx
        stageScale = $stageScale
        sockets    = $sockets
    }
    $rigJsonDir = if ($outDir -match '[\\/]src[\\/]Species[\\/]') {
        Join-Path $PSScriptRoot "rigs"
    } else {
        $outDir
    }
    if (-not (Test-Path -LiteralPath $rigJsonDir)) {
        New-Item -ItemType Directory -Path $rigJsonDir -Force | Out-Null
    }
    $rigJsonPath = Join-Path $rigJsonDir "${speciesId}_storybook_rig.json"
    [System.IO.File]::WriteAllText($rigJsonPath, ($rigObj | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))

    # Generated runtime rig module consumed by ns.Paperdoll (listed in Azerotchi.toc after Core\Assets.lua)
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("-- GENERATED by addons/Azerotchi/art/bake_storybook_sheet.ps1 from art/rigs/$speciesId.json (#469).")
    [void]$sb.AppendLine("-- Do not edit by hand: re-run the baker (add -RigOnly to skip rewriting the sprite sheet).")
    [void]$sb.AppendLine("-- Per-stage, per-pose, per-frame rig sockets as normalized { x, y } sprite coordinates in")
    [void]$sb.AppendLine("-- [-0.5, +0.5] (Y-up, relative to the sampled cell center). ns.Paperdoll scales them linearly")
    [void]$sb.AppendLine("-- to any rendered sprite size, so wearables never drift between Shell, Roam, Wardrobe, and Daycare.")
    [void]$sb.AppendLine("---@type string, AzerotchiNS")
    [void]$sb.AppendLine("local _, ns = ...")
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("ns.Assets.STORYBOOK_RIGS.$speciesId = {")
    [void]$sb.AppendLine("    stageScale = { baby = $(& $fmtNum $stageScale.baby), adult = $(& $fmtNum $stageScale.adult) },")
    [void]$sb.AppendLine("    sockets = {")
    foreach ($st in @("baby", "adult")) {
        [void]$sb.AppendLine("        $st = {")
        foreach ($rowName in $ANIM_ROWS) {
            [void]$sb.AppendLine("            $rowName = {")
            foreach ($fr in $sockets[$st][$rowName]) {
                $cells = @($SOCKET_IDS | ForEach-Object { "$_ = { $(& $fmtNum $fr[$_][0]), $(& $fmtNum $fr[$_][1]) }" })
                [void]$sb.AppendLine("                { $($cells -join ', ') },")
            }
            [void]$sb.AppendLine("            },")
        }
        [void]$sb.AppendLine("        },")
    }
    [void]$sb.AppendLine("    },")
    [void]$sb.AppendLine("}")
    $luaDir = if ($rigLuaDir) { $rigLuaDir } else { $outDir }
    if (-not (Test-Path -LiteralPath $luaDir)) {
        New-Item -ItemType Directory -Path $luaDir -Force | Out-Null
    }
    $rigLuaPath = Join-Path $luaDir "StorybookRig.lua"
    [System.IO.File]::WriteAllText($rigLuaPath, $sb.ToString().Replace("`r`n", "`n"), [System.Text.UTF8Encoding]::new($false))

    $guttersClean = [StorybookCutoutBaker]::VerifyCellGuttersTransparent($sheet, $cols, $rows, $cellSize, $gutterPx)
    $sheet.Dispose()

    $sheetBytes = if (Test-Path -LiteralPath $sheetPath) { (Get-Item -LiteralPath $sheetPath).Length } else { 0 }
    return [ordered]@{
        SheetPath    = $sheetPath
        SheetBytes   = $sheetBytes
        Width        = $sheetW
        Height       = $sheetH
        GuttersClean = $guttersClean
        RigJsonPath  = $rigJsonPath
        RigLuaPath   = $rigLuaPath
        Sockets      = $sockets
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
            # Every stage/row/frame must carry all 4 normalized rig sockets inside the sampled cell window
            foreach ($st in @("baby", "adult")) {
                foreach ($rowName in $ANIM_ROWS) {
                    $frames = @($res.Sockets[$st][$rowName])
                    if ($frames.Count -ne 4) { throw "Expected 4 socket frames for $st/$rowName, got $($frames.Count)" }
                    foreach ($fr in $frames) {
                        foreach ($sid in @("crown", "eyes", "neck", "hull")) {
                            $p = $fr[$sid]
                            if ($null -eq $p -or [Math]::Abs([double]$p[0]) -gt 0.5 -or [Math]::Abs([double]$p[1]) -gt 0.5) {
                                throw "Socket $sid out of normalized range for $st/$rowName"
                            }
                        }
                        if ([double]$fr.crown[1] -le [double]$fr.eyes[1] -and $rowName -eq "idle") {
                            throw "Crown socket must sit above the eye socket on the idle pose"
                        }
                    }
                }
            }
            if (-not (Test-Path -LiteralPath $res.RigLuaPath)) {
                throw "StorybookRig.lua was not generated!"
            }
            Write-Host "PASS: Storybook Cutout Baker self-test ($($res.Width)x$($res.Height), format=$Format, ${kb} KB, gutters=${GutterPx}px clean, 4 rig sockets x 160 frames)" -ForegroundColor Green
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
    $res = Bake-SpeciesSheet $speciesId $babyKit $adultKit $locomotion $babyGeom $adultGeom $OutputDir $Format $CellSize $GutterPx $PreviewPng $SocketPreviewPng $RigOnly.IsPresent
    $kb = [Math]::Round($res.SheetBytes / 1024.0, 1)
    $verb = if ($RigOnly) { "Re-rigged" } else { "Baked" }
    Write-Host "$verb $speciesId ($($res.Width)x$($res.Height), format=$Format, ${kb} KB, gutters=${GutterPx}px clean):" -ForegroundColor Green
    Write-Host "  Sheet:   $($res.SheetPath)$(if ($RigOnly) { ' (unchanged)' })"
    Write-Host "  Rig:     $($res.RigJsonPath)"
    Write-Host "  Lua:     $($res.RigLuaPath)"
    if ($PreviewPng) {
        Write-Host "  Preview: $PreviewPng"
    }
    if ($SocketPreviewPng) {
        Write-Host "  Sockets: $SocketPreviewPng"
    }
    if ($Verify) {
        & (Join-Path $PSScriptRoot "verify_storybook_qa.ps1") -Species $speciesId -SheetPath $res.SheetPath -RigLuaPath $res.RigLuaPath -SkipGlobalAtlases -StrictWarnings
        if ($LASTEXITCODE -ne 0) {
            throw "Storybook QA verification failed for '$speciesId'!"
        }
    }
} finally {
    Dispose-PartKit $babyKit
    Dispose-PartKit $adultKit
}
