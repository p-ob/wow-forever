<#
.SYNOPSIS
    Extracts #FF00FF chroma-keyed Storybook wearable cosmetics (front, side, back) and packs
    them into addons/Azerotchi/src/Textures/cosmetics_storybook.tga (4x20 atlas of 64x64 cells,
    RLE Type-10 TGA, 2px transparent gutters), stamping every cell to its rig socket's canonical
    contact rim (#461, #469).
.DESCRIPTION
    Each wearable attaches to one rig socket (crown, eyes, neck, hull). Instead of storing
    per-item overlayX / overlayY magic numbers, every cell is stamped so the item's contact rim
    lands on a fixed line in the cell:
      crown: the item's brow / crown contact line sits on the crown rim line (0.78), allowing
             hanging pom-poms, cheek-guards, and bandana tails to drape into the lower 22%
             and floating halos to hover with natural crown clearance
      eyes:  the item's eye-level strap / lens line sits on the eyes line (0.50)
      neck:  the item's vertical center sits on the neck line (0.50)
      hull:  the item's top opaque row (gunwale) sits on the hull line (0.35)
    and is horizontally registered to the mannequin skull/eye center. At runtime ns.Paperdoll
    lands that canonical line directly on the baked rig socket for the current species, stage,
    pose, and frame.
.PARAMETER CellSize
    Atlas cell size in pixels (default 64).
.PARAMETER GutterPx
    Transparent gutter on every cell edge (default 2).
.PARAMETER MannequinKey
    Forces neutral-gray mannequin keying on every sheet regardless of per-entry `mannequin`.
#>
[CmdletBinding()]
param(
    [int]$CellSize = 64,
    [int]$GutterPx = 2,
    [switch]$MannequinKey
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

# Canonical contact-rim lines (fraction of the cell height from the TOP) per rig socket.
# MUST match Paperdoll.CANONICAL_RIM in src/Core/Paperdoll.lua (cross-checked by tests/Paperdoll.tests.lua).
$CANONICAL_RIM = @{ crown = 0.78; eyes = 0.50; neck = 0.50; hull = 0.35 }

# Reuse StorybookCutoutBaker's chroma-key extractor & RLE Type-10 TGA encoder
$bakerPath = Join-Path $PSScriptRoot "bake_storybook_sheet.ps1"
if (-not ("StorybookCutoutBaker" -as [type])) {
    & $bakerPath -SelfTest | Out-Null
}

if (-not ("StorybookMannequinKeyer" -as [type])) {
    Add-Type -ReferencedAssemblies @("System.Drawing") -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class StorybookMannequinKeyer
{
    private static bool IsMagentaBg(byte r, byte g, byte b)
    {
        return r > 135 && b > 135 && g < 120 && (b - r) <= 52 && (r - g) > 50 && (b - g) > 50;
    }

    private static bool IsPureChromaSeed(byte r, byte g, byte b)
    {
        return r >= 208 && b >= 208 && g <= 58 && Math.Abs(r - b) <= 28;
    }

    private static void KeyOutMannequinBuffer(byte[] buf, int w, int h, int stride, int chromaTol, int minLum, int maxLum)
    {
        bool[] keyed = new bool[w * h];
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int i = y * stride + x * 4;
                byte b = buf[i], gr = buf[i + 1], r = buf[i + 2], a = buf[i + 3];
                if (a == 0) continue;
                int mx = Math.Max(r, Math.Max(gr, b));
                int mn = Math.Min(r, Math.Min(gr, b));
                int lum = (r + gr + b) / 3;
                if ((mx - mn) <= chromaTol && lum >= minLum && lum <= maxLum)
                {
                    buf[i] = buf[i + 1] = buf[i + 2] = buf[i + 3] = 0;
                    keyed[y * w + x] = true;
                }
            }
        }

        // 2-pass halo cleanup adjacent to keyed mannequin pixels (clears AA blends between #808080 and #FF00FF)
        int[] dx8 = { -1, 1, 0, 0, -1, 1, -1, 1 };
        int[] dy8 = { 0, 0, -1, 1, -1, -1, 1, 1 };
        for (int pass = 0; pass < 2; pass++)
        {
            bool[] nextKeyed = (bool[])keyed.Clone();
            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    int p = y * w + x;
                    int i = y * stride + x * 4;
                    byte b = buf[i], gr = buf[i + 1], r = buf[i + 2], a = buf[i + 3];
                    if (a == 0) continue;
                    bool nearKeyed = false;
                    for (int d = 0; d < 8; d++)
                    {
                        int nx = x + dx8[d], ny = y + dy8[d];
                        if (nx >= 0 && nx < w && ny >= 0 && ny < h && keyed[ny * w + nx])
                        {
                            nearKeyed = true;
                            break;
                        }
                    }
                    if (!nearKeyed) continue;
                    int mx = Math.Max(r, Math.Max(gr, b));
                    int mn = Math.Min(r, Math.Min(gr, b));
                    int lum = (r + gr + b) / 3;
                    bool softGray = (mx - mn) <= (chromaTol + 14) && lum >= (minLum - 28) && lum <= (maxLum + 28);
                    bool grayMagentaAA = r > (gr + 14) && b > (gr + 14) && Math.Abs(r - b) <= 34 && gr >= 28 && gr <= 160;
                    if (softGray || grayMagentaAA)
                    {
                        buf[i] = buf[i + 1] = buf[i + 2] = buf[i + 3] = 0;
                        nextKeyed[p] = true;
                    }
                }
            }
            keyed = nextKeyed;
        }

        // Remove tiny stray mannequin-outline fragments while keeping multi-part wearables (laurel branches, winged halos)
        int[] compId = new int[w * h];
        var compCounts = new List<int> { 0 };
        var q = new Queue<int>();
        int nextComp = 0, bestCount = 0;
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int p = y * w + x;
                if (compId[p] != 0 || buf[y * stride + x * 4 + 3] <= 20) continue;
                nextComp++;
                int cnt = 0;
                compId[p] = nextComp;
                q.Enqueue(p);
                while (q.Count > 0)
                {
                    int cur = q.Dequeue();
                    cnt++;
                    int cx0 = cur % w, cy0 = cur / w;
                    for (int dy = -2; dy <= 2; dy++)
                    {
                        for (int dx = -2; dx <= 2; dx++)
                        {
                            int nx = cx0 + dx, ny = cy0 + dy;
                            if (nx >= 0 && nx < w && ny >= 0 && ny < h)
                            {
                                int np = ny * w + nx;
                                if (compId[np] == 0 && buf[ny * stride + nx * 4 + 3] > 20)
                                {
                                    compId[np] = nextComp;
                                    q.Enqueue(np);
                                }
                            }
                        }
                    }
                }
                compCounts.Add(cnt);
                if (cnt > bestCount) bestCount = cnt;
            }
        }

        int minKeep = Math.Max(24, (int)(bestCount * 0.025));
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int cid = compId[y * w + x];
                if (cid == 0 || compCounts[cid] < minKeep)
                {
                    int i = y * stride + x * 4;
                    buf[i] = buf[i + 1] = buf[i + 2] = buf[i + 3] = 0;
                }
            }
        }
    }

    /// <summary>
    /// Clears neutral-gray mannequin pixels (low chroma, mid luminance) from an extracted part and
    /// re-trims it to the remaining item's alpha bounding box.
    /// </summary>
    public static Bitmap KeyAndTrim(Bitmap src, int chromaTol, int minLum, int maxLum)
    {
        int w = src.Width, h = src.Height;
        var copy = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(copy))
        {
            g.CompositingMode = CompositingMode.SourceCopy;
            g.DrawImage(src, new Rectangle(0, 0, w, h));
        }
        var bd = copy.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        byte[] buf = new byte[bd.Stride * h];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);

        KeyOutMannequinBuffer(buf, w, h, bd.Stride, chromaTol, minLum, maxLum);

        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                if (buf[y * bd.Stride + x * 4 + 3] > 20)
                {
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                }
            }
        }
        Marshal.Copy(buf, 0, bd.Scan0, buf.Length);
        copy.UnlockBits(bd);
        if (maxX < minX || maxY < minY) return copy;
        var trimmed = new Bitmap(maxX - minX + 1, maxY - minY + 1, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(trimmed))
        {
            g.CompositingMode = CompositingMode.SourceCopy;
            g.DrawImage(copy, new Rectangle(0, 0, trimmed.Width, trimmed.Height), new Rectangle(minX, minY, trimmed.Width, trimmed.Height), GraphicsUnit.Pixel);
        }
        copy.Dispose();
        return trimmed;
    }

    /// <summary>
    /// Extracts a cell from a mannequin-masked #FF00FF master sheet, measures the #808080 dummy
    /// head's anatomical centerline and socket anchor (crown brow line or eye line) BEFORE keying
    /// out the mannequin, and returns the trimmed item bitmap plus its anchor point (in trimmed
    /// pixel coordinates) so hanging cheek-guards, pom-poms, bandana tails, single-eye loupes,
    /// and floating halos register cleanly to the rig socket without shifting or popping.
    /// </summary>
    public static Bitmap ExtractMannequinCell(
        Bitmap src, int col, int row, int cols, int rows, string socket, bool isSideView,
        out float anchorX, out float anchorY, int insetPx = 6, float sideRotateDeg = 0.0f)
    {
        int fullW = src.Width / cols;
        int fullH = src.Height / rows;
        int cx = col * fullW + insetPx;
        int cy = row * fullH + insetPx;
        int cw = Math.Max(1, fullW - insetPx * 2);
        int ch = Math.Max(1, fullH - insetPx * 2);

        var cell = new Bitmap(cw, ch, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(cell))
        {
            g.CompositingMode = CompositingMode.SourceCopy;
            g.DrawImage(src, new Rectangle(0, 0, cw, ch), new Rectangle(cx, cy, cw, ch), GraphicsUnit.Pixel);
        }

        var bd = cell.LockBits(new Rectangle(0, 0, cw, ch), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        byte[] buf = new byte[bd.Stride * ch];
        Marshal.Copy(bd.Scan0, buf, 0, buf.Length);

        // 1) Measure the uncovered lower #808080 neck cylinder AND flood-fill the contiguous lower
        //    #808080 neck/face/forehead region BEFORE keying. Because solid hat/crown/wreath bands
        //    block the upward flood-fill, `lowerGray` never leaks into gray skull domes peeking out
        //    between upper crown points!
        double sumNeckX = 0;
        long neckCount = 0;
        int neckBotY = -1;
        int yStart = Math.Max(0, (int)(ch * 0.72));
        int yEnd = ch - 1;
        bool[] preGray = new bool[cw * ch];
        for (int y = 0; y < ch; y++)
        {
            int rowOff = y * bd.Stride;
            for (int x = 0; x < cw; x++)
            {
                int i = rowOff + x * 4;
                byte b = buf[i], gr = buf[i + 1], r = buf[i + 2];
                int mx = Math.Max(r, Math.Max(gr, b));
                int mn = Math.Min(r, Math.Min(gr, b));
                int lum = (r + gr + b) / 3;
                if ((mx - mn) <= 18 && lum >= 88 && lum <= 168)
                {
                    preGray[y * cw + x] = true;
                    if (y >= yStart && y <= yEnd)
                    {
                        sumNeckX += x;
                        neckCount++;
                        if (y > neckBotY) neckBotY = y;
                    }
                }
            }
        }
        if (neckBotY < 0) neckBotY = (int)Math.Round(0.9312 * fullH) - insetPx;
        float mCenterX = neckCount > 50 ? (float)(sumNeckX / neckCount) : (cw * 0.5f);
        float headCy = neckBotY - 0.3712f * fullH;
        float mEyeY = headCy - 0.42f * 0.04f * fullH;
        float mCrownY = headCy - 0.42f * 0.26f * fullH;

        bool[] lowerGray = new bool[cw * ch];
        var gq = new Queue<int>();
        int seedRow = Math.Max(0, neckBotY - 8);
        for (int sy = seedRow; sy <= neckBotY; sy++)
        {
            for (int sx = 0; sx < cw; sx++)
            {
                int p = sy * cw + sx;
                if (preGray[p] && !lowerGray[p])
                {
                    lowerGray[p] = true;
                    gq.Enqueue(p);
                }
            }
        }
        int[] gdx = { -1, 1, 0, 0 };
        int[] gdy = { 0, 0, -1, 1 };
        while (gq.Count > 0)
        {
            int p = gq.Dequeue();
            int px = p % cw, py = p / cw;
            for (int d = 0; d < 4; d++)
            {
                int nx = px + gdx[d], ny = py + gdy[d];
                if (nx >= 0 && nx < cw && ny >= 0 && ny < ch)
                {
                    int np = ny * cw + nx;
                    if (preGray[np] && !lowerGray[np])
                    {
                        lowerGray[np] = true;
                        gq.Enqueue(np);
                    }
                }
            }
        }

        // For each column across the head, find the top edge of `lowerGray` where it meets the bottom
        // rim of the hat/crown above it (ignoring bare-skull columns that exit directly into #FF00FF).
        var contactX = new List<double>();
        var contactY = new List<double>();
        if (socket == "crown")
        {
            int xLo = Math.Max(2, (int)Math.Round(mCenterX - 0.25f * fullW));
            int xHi = Math.Min(cw - 3, (int)Math.Round(mCenterX + 0.25f * fullW));
            for (int x = xLo; x <= xHi; x++)
            {
                // Walk UPWARD from the lower head/neck inside `lowerGray` and stop at its FIRST upper
                // boundary (so open-center items like laurel_wreath stop at the underside of each branch
                // rather than jumping into exposed gray skull above the branch).
                int firstGrayY = -1;
                for (int y = neckBotY; y >= 5; y--)
                {
                    if (lowerGray[y * cw + x]) { firstGrayY = y; break; }
                }
                if (firstGrayY < 5) continue;
                int topGrayY = firstGrayY;
                while (topGrayY > 4 && lowerGray[(topGrayY - 1) * cw + x]) topGrayY--;
                if (topGrayY <= 4) continue;
                int checkY = topGrayY - 1;
                for (int step = 0; step < 2 && checkY >= 2; step++)
                {
                    int ci = checkY * bd.Stride + x * 4;
                    byte cb = buf[ci], cg = buf[ci + 1], cr = buf[ci + 2];
                    int cmx = Math.Max(cr, Math.Max(cg, cb));
                    int cmn = Math.Min(cr, Math.Min(cg, cb));
                    if ((cmx - cmn) <= 22 && !IsMagentaBg(cr, cg, cb)) checkY--;
                    else break;
                }
                int ii = checkY * bd.Stride + x * 4;
                byte ib = buf[ii], ig = buf[ii + 1], ir = buf[ii + 2];
                if (!IsMagentaBg(ir, ig, ib) && !IsPureChromaSeed(ir, ig, ib))
                {
                    contactX.Add(x);
                    contactY.Add(checkY);
                }
            }
        }

        // 2) Flood-fill + enclosed pure-magenta seed chroma key + 2-pass border defringe
        bool[] visited = new bool[cw * ch];
        var q = new Queue<int>();
        Action<int, int> trySeed = (x, y) =>
        {
            int p = y * cw + x;
            if (visited[p]) return;
            int idx = y * bd.Stride + x * 4;
            if (IsMagentaBg(buf[idx + 2], buf[idx + 1], buf[idx]))
            {
                visited[p] = true;
                q.Enqueue(p);
            }
        };
        for (int x = 0; x < cw; x++) { trySeed(x, 0); trySeed(x, ch - 1); }
        for (int y = 0; y < ch; y++) { trySeed(0, y); trySeed(cw - 1, y); }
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
        int[] dx4 = { -1, 1, 0, 0 };
        int[] dy4 = { 0, 0, -1, 1 };
        while (q.Count > 0)
        {
            int p = q.Dequeue();
            int x = p % cw, y = p / cw;
            int idx = y * bd.Stride + x * 4;
            buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
            for (int d = 0; d < 4; d++)
            {
                int nx = x + dx4[d], ny = y + dy4[d];
                if (nx >= 0 && nx < cw && ny >= 0 && ny < ch)
                {
                    int np = ny * cw + nx;
                    if (!visited[np])
                    {
                        int nidx = ny * bd.Stride + nx * 4;
                        if (IsMagentaBg(buf[nidx + 2], buf[nidx + 1], buf[nidx]))
                        {
                            visited[np] = true;
                            q.Enqueue(np);
                        }
                    }
                }
            }
        }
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
                        int nx = x + dx4[d], ny = y + dy4[d];
                        if (nx >= 0 && nx < cw && ny >= 0 && ny < ch && snap[ny * bd.Stride + nx * 4 + 3] == 0)
                        {
                            nearTrans = true;
                            break;
                        }
                    }
                    if (!nearTrans) continue;
                    if (pass == 0 && r > 150 && b > 150 && g < 98 && (b - r) <= 52 && (r - g) > 60 && (b - g) > 60)
                    {
                        buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                    }
                    else if (pass == 1 && r > 100 && b > 100 && g < 110 && (b - r) <= 60 && (r - g) > 28 && (b - g) > 28)
                    {
                        buf[idx] = buf[idx + 2] = (byte)((r + g) / 2);
                        buf[idx]     = (byte)((b + g) / 2);
                        buf[idx + 3] = (byte)(a * 0.45);
                    }
                }
            }
        }

        // 3) Key out the #808080 dummy head and stray AA specks
        KeyOutMannequinBuffer(buf, cw, ch, bd.Stride, 18, 82, 178);
        Marshal.Copy(buf, 0, bd.Scan0, buf.Length);
        cell.UnlockBits(bd);

        // 4) Measure the horizontal midpoint and tilt of the hat's actual skull-contact band.
        //    Level tilted side-view or back-view hat bands so the brim sits horizontal, and use
        //    the contact band's horizontal midpoint on Front/Back views so a slightly off-center
        //    painting on the mannequin (e.g. winter_hat back view with left pom-pom) still centers
        //    its fur band squarely on the companion's skull.
        double meanContactY = -1.0;
        double bandCenterX = mCenterX;
        if (contactX.Count >= 16)
        {
            double sx = 0, sy = 0;
            double minCX = contactX[0], maxCX = contactX[0];
            for (int k = 0; k < contactX.Count; k++)
            {
                double cxk = contactX[k];
                sx += cxk;
                sy += contactY[k];
                if (cxk < minCX) minCX = cxk;
                if (cxk > maxCX) maxCX = cxk;
            }
            double mx0 = sx / contactX.Count;
            meanContactY = sy / contactY.Count;
            bandCenterX = (minCX + maxCX) * 0.5;
            if (socket == "crown")
            {
                double num = 0, den = 0;
                for (int k = 0; k < contactX.Count; k++)
                {
                    double dx = contactX[k] - mx0;
                    num += dx * (contactY[k] - meanContactY);
                    den += dx * dx;
                }
                if (den > 100.0)
                {
                    // Measure the keyed-out hat's OWN bottom brim contour (ignoring hanging tassels/pom-poms >12px
                    // below meanContactY) so hats whose painted side visor is ALREADY horizontal (e.g. adventurer_cap,
                    // brewfest_hat, gear_hunter) are never over-rotated by the curved #808080 nape-to-forehead line!
                    var bdB = cell.LockBits(new Rectangle(0, 0, cw, ch), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                    byte[] bufB = new byte[bdB.Stride * ch];
                    Marshal.Copy(bdB.Scan0, bufB, 0, bufB.Length);
                    cell.UnlockBits(bdB);
                    int yCap = Math.Min(ch - 1, (int)Math.Round(meanContactY + 12));
                    var bxs = new List<double>();
                    var bys = new List<double>();
                    for (int x = 4; x < cw - 4; x++)
                    {
                        int botY = -1;
                        bool hangsBelowCap = (yCap + 4 < ch) && (bufB[(yCap + 4) * bdB.Stride + x * 4 + 3] > 64);
                        if (hangsBelowCap) continue; // skip hanging pom-pom / bandana knot columns
                        for (int y = 0; y <= yCap; y++)
                        {
                            if (bufB[y * bdB.Stride + x * 4 + 3] > 80) botY = y;
                        }
                        if (botY >= (int)(meanContactY - 36)) { bxs.Add(x); bys.Add(botY); }
                    }
                    double brimTiltDeg = 0.0;
                    if (bxs.Count >= 20)
                    {
                        // Trim outer 10% tips on each end to measure the main structural brim line
                        int trim = bxs.Count / 10;
                        double bmx = 0, bmy = 0;
                        int n = bxs.Count - 2 * trim;
                        for (int k = trim; k < bxs.Count - trim; k++) { bmx += bxs[k]; bmy += bys[k]; }
                        bmx /= n; bmy /= n;
                        double bnum = 0, bden = 0;
                        for (int k = trim; k < bxs.Count - trim; k++)
                        {
                            double dx = bxs[k] - bmx;
                            bnum += dx * (bys[k] - bmy);
                            bden += dx * dx;
                        }
                        if (bden > 100.0) brimTiltDeg = Math.Atan(bnum / bden) * 180.0 / Math.PI;
                    }
                    bool shouldLevel = isSideView && (brimTiltDeg < -4.5);
                    float fixDeg = 0.0f;
                    if (shouldLevel)
                    {
                        fixDeg = (float)Math.Max(-28.0, Math.Min(28.0, -brimTiltDeg));
                    }
                    if (isSideView && Math.Abs(sideRotateDeg) > 0.1f)
                    {
                        fixDeg += sideRotateDeg;
                    }
                    if (Math.Abs(fixDeg) > 0.1f)
                    {
                        float pivX = mCenterX;
                        var leveled = new Bitmap(cw, ch, PixelFormat.Format32bppArgb);
                        using (var gl = Graphics.FromImage(leveled))
                        {
                            gl.Clear(Color.Transparent);
                            gl.InterpolationMode = InterpolationMode.HighQualityBicubic;
                            gl.PixelOffsetMode = PixelOffsetMode.HighQuality;
                            gl.SmoothingMode = SmoothingMode.HighQuality;
                            gl.TranslateTransform(pivX, (float)meanContactY);
                            gl.RotateTransform(fixDeg);
                            gl.TranslateTransform(-pivX, -(float)meanContactY);
                            gl.DrawImage(cell, 0, 0);
                        }
                        cell.Dispose();
                        cell = leveled;
                    }
                }
            }
        }

        // 5) Re-scan tight alpha bounds and measure socket anchor on the clean (and leveled) bitmap
        var bd2 = cell.LockBits(new Rectangle(0, 0, cw, ch), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] buf2 = new byte[bd2.Stride * ch];
        Marshal.Copy(bd2.Scan0, buf2, 0, buf2.Length);
        cell.UnlockBits(bd2);

        int minX = cw, minY = ch, maxX = -1, maxY = -1;
        int browBandHalfW = Math.Max(8, (int)Math.Round(fullW * 0.13));
        int browSearchMaxY = (int)Math.Round(mEyeY);
        int centerBrowBotY = -1;
        int centerStrapMinY = ch, centerStrapMaxY = -1;
        int rimSliceLoY = meanContactY > 0 ? Math.Max(0, (int)Math.Round(meanContactY - 0.055 * fullH)) : -1;
        int rimSliceHiY = meanContactY > 0 ? Math.Min(ch - 1, (int)Math.Round(meanContactY)) : -2;
        int rimBandMinX = cw, rimBandMaxX = -1;
        for (int y = 0; y < ch; y++)
        {
            for (int x = 0; x < cw; x++)
            {
                if (buf2[y * bd2.Stride + x * 4 + 3] > 20)
                {
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                    if (y >= rimSliceLoY && y <= rimSliceHiY && buf2[y * bd2.Stride + x * 4 + 3] > 80)
                    {
                        if (x < rimBandMinX) rimBandMinX = x;
                        if (x > rimBandMaxX) rimBandMaxX = x;
                    }
                    if (Math.Abs(x - mCenterX) <= browBandHalfW)
                    {
                        if (y <= browSearchMaxY && y > centerBrowBotY) centerBrowBotY = y;
                        if (y < centerStrapMinY) centerStrapMinY = y;
                        if (y > centerStrapMaxY) centerStrapMaxY = y;
                    }
                }
            }
        }

        if (maxX < minX || maxY < minY)
        {
            anchorX = cw * 0.5f;
            anchorY = ch * 0.5f;
            return cell;
        }

        float cellAnchorX = mCenterX;
        float cellAnchorY;
        if (socket == "eyes")
        {
            if (isSideView)
            {
                // Side-view eyewear spans from back-of-skull (left strap) to front-of-eye (right lens).
                // Center horizontally on the item's own bounding-box midpoint (so compact side straps never
                // shift off-center) and vertically on the main lower eye lens (weighting by row glass count^2
                // so a small flipped-up auxiliary jeweler's lens above the main monocle never pulls Y up!).
                int itemW = Math.Max(1, maxX - minX + 1);
                int lensX0 = maxX - Math.Max(6, (int)Math.Round(itemW * 0.42));
                int lensMinY = ch, lensMaxY = -1;
                double weightedGlassY = 0.0, weightSum = 0.0;
                for (int y = minY; y <= maxY; y++)
                {
                    int rowGlassCnt = 0;
                    for (int x = lensX0; x <= maxX; x++)
                    {
                        int pi = y * bd2.Stride + x * 4;
                        byte pb = buf2[pi], pg = buf2[pi + 1], pr = buf2[pi + 2], pa = buf2[pi + 3];
                        if (pa > 40)
                        {
                            if (y < lensMinY) lensMinY = y;
                            if (y > lensMaxY) lensMaxY = y;
                            if (pa > 140 && ((pb - pr) > 15 || (pg - pr) > 12))
                            {
                                rowGlassCnt++;
                            }
                        }
                    }
                    if (rowGlassCnt > 0)
                    {
                        double w = (double)rowGlassCnt * rowGlassCnt;
                        weightedGlassY += y * w;
                        weightSum += w;
                    }
                }
                cellAnchorX = (minX + maxX) * 0.5f;
                if (weightSum > 0.0)
                {
                    cellAnchorY = (float)(weightedGlassY / weightSum);
                }
                else
                {
                    cellAnchorY = lensMaxY >= lensMinY ? (lensMinY + lensMaxY) * 0.5f : mEyeY;
                }
            }
            else
            {
                // Front / Back eyewear: for single-eye loupes on Front view (asymmetric cyan glass lens left of
                // mCenterX with an upward-arched brow strap on the right), anchor Y directly on the cyan glass lens
                // center (so the monocle covers the eye while the brow strap arches ABOVE the uncovered right eye!)
                // and anchor X so the monocle centers squarely on the viewer-left eye.
                double gSumX = 0, gSumY = 0; int gCnt = 0;
                if (col == 0)
                {
                    for (int y = minY; y <= maxY; y++)
                    {
                        for (int x = minX; x <= maxX; x++)
                        {
                            int pi = y * bd2.Stride + x * 4;
                            if (buf2[pi + 3] > 150 && (buf2[pi] - buf2[pi + 2]) > 20) { gSumX += x; gSumY += y; gCnt++; }
                        }
                    }
                }
                if (col == 0 && gCnt > 20 && ((gSumX / gCnt) - mCenterX) < -14.0)
                {
                    cellAnchorX = (float)(gSumX / gCnt) + 0.135f * fullW;
                    cellAnchorY = (float)(gSumY / gCnt);
                }
                else
                {
                    cellAnchorY = (centerStrapMaxY >= centerStrapMinY) ? (centerStrapMinY + centerStrapMaxY) * 0.5f : mEyeY;
                }
            }
        }
        else if (socket == "crown")
        {
            if (contactX.Count >= 16)
            {
                if (!isSideView)
                {
                    cellAnchorX = (float)bandCenterX;
                }
                cellAnchorY = (float)meanContactY;
            }
            else
            {
                // Floating halo / winged halo (zero mannequin skull contact): center horizontally on its
                // symmetrical bounding box for Front/Back and seat the bottom of the halo/wings slightly
                // above the crown socket so it hovers cleanly clear of ear tufts.
                if (!isSideView)
                {
                    cellAnchorX = (minX + maxX) * 0.5f;
                }
                cellAnchorY = maxY + 0.015f * fullH;
            }
        }
        else
        {
            cellAnchorY = (minY + maxY) * 0.5f;
        }

        var trimmed = new Bitmap(maxX - minX + 1, maxY - minY + 1, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(trimmed))
        {
            g.CompositingMode = CompositingMode.SourceCopy;
            g.DrawImage(cell, new Rectangle(0, 0, trimmed.Width, trimmed.Height), new Rectangle(minX, minY, trimmed.Width, trimmed.Height), GraphicsUnit.Pixel);
        }
        cell.Dispose();

        anchorX = cellAnchorX - minX;
        anchorY = cellAnchorY - minY;
        return trimmed;
    }
}
'@
}

$artDir = $PSScriptRoot
$cosDir = Join-Path $artDir "cosmetics"
$outPath = Join-Path (Join-Path (Split-Path -Parent $artDir) "src\Textures") "cosmetics_storybook.tga"

$cols = 4
$rows = 24
$atlas = [System.Drawing.Bitmap]::new($cols * $CellSize, $rows * $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$ga = [System.Drawing.Graphics]::FromImage($atlas)
$ga.Clear([System.Drawing.Color]::Transparent)
$ga.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$ga.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$ga.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

function Get-AnchoredScale([System.Drawing.Bitmap]$part, [double]$ax, [double]$ay, [double]$fillRatio, [string]$socket) {
    $inner = $CellSize - ($GutterPx * 2)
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

function Stamp-AnchoredCell([System.Drawing.Bitmap]$part, [int]$cellIdx, [double]$ax, [double]$ay, [double]$sc, [string]$socket) {
    $inner = $CellSize - ($GutterPx * 2)
    $rimPx = $GutterPx + [double]$CANONICAL_RIM[$socket] * $inner
    $dw = [Math]::Max(1, [int][Math]::Round($part.Width * $sc))
    $dh = [Math]::Max(1, [int][Math]::Round($part.Height * $sc))
    $ox = [int][Math]::Round(($CellSize * 0.5) - ($ax * $sc))
    $oy = [int][Math]::Round($rimPx - ($ay * $sc))

    $cellBmp = [System.Drawing.Bitmap]::new($CellSize, $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gc = [System.Drawing.Graphics]::FromImage($cellBmp)
    $gc.Clear([System.Drawing.Color]::Transparent)
    $gc.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $gc.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $gc.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $gc.DrawImage($part, [System.Drawing.Rectangle]::new($ox, $oy, $dw, $dh))
    $gc.Dispose()

    [StorybookCutoutBaker]::EnforceTransparentGutter($cellBmp, $GutterPx)

    $c = $cellIdx % $cols
    $r = [int][Math]::Floor($cellIdx / $cols)
    $ga.DrawImage($cellBmp, $c * $CellSize, $r * $CellSize, $CellSize, $CellSize)
    $cellBmp.Dispose()
}

function Stamp-CosmeticCell([System.Drawing.Bitmap]$part, [int]$cellIdx, [double]$fillRatio, [string]$socket) {
    if (-not $CANONICAL_RIM.ContainsKey($socket)) {
        throw "Unknown rig socket '$socket' (expected crown, eyes, neck, or hull)"
    }
    if ($MannequinKey) {
        $part = [StorybookMannequinKeyer]::KeyAndTrim($part, 18, 82, 178)
    }
    $inner = $CellSize - ($GutterPx * 2)
    $rimPx = $GutterPx + [double]$CANONICAL_RIM[$socket] * $inner
    $maxW = $inner * $fillRatio
    $maxH = $inner * $fillRatio
    $above = $rimPx - $GutterPx
    $below = ($CellSize - $GutterPx) - $rimPx
    switch ($socket) {
        "crown" { $maxH = [Math]::Min($maxH, $above) }
        "hull"  { $maxH = [Math]::Min($maxH, $below) }
        default { $maxH = [Math]::Min($maxH, 2.0 * [Math]::Min($above, $below)) }
    }
    $sc = [Math]::Min($maxW / $part.Width, $maxH / $part.Height)
    $dw = [Math]::Max(1, [int][Math]::Round($part.Width * $sc))
    $dh = [Math]::Max(1, [int][Math]::Round($part.Height * $sc))

    $ox = [int][Math]::Floor(($CellSize - $dw) / 2.0)
    $viewIdx = $cellIdx % $cols
    $oy = switch ($socket) {
        "crown" { [int][Math]::Round($rimPx - $dh) }
        "hull"  { [int][Math]::Round($rimPx) }
        "neck"  {
            # Front/Side neck scarves have hanging chest-tails below the collar wrap (~34% down from top);
            # Back view is a pure wrapped knit nape collar centered at 50%.
            $collarFrac = if ($viewIdx -eq 2) { 0.50 } else { 0.34 }
            [int][Math]::Round($rimPx - $dh * $collarFrac)
        }
        default { [int][Math]::Round($rimPx - $dh / 2.0) }
    }

    $cellBmp = [System.Drawing.Bitmap]::new($CellSize, $CellSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gc = [System.Drawing.Graphics]::FromImage($cellBmp)
    $gc.Clear([System.Drawing.Color]::Transparent)
    $gc.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $gc.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $gc.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $gc.DrawImage($part, [System.Drawing.Rectangle]::new($ox, $oy, $dw, $dh))
    $gc.Dispose()
    if ($MannequinKey) { $part.Dispose() }

    [StorybookCutoutBaker]::EnforceTransparentGutter($cellBmp, $GutterPx)

    $c = $cellIdx % $cols
    $r = [int][Math]::Floor($cellIdx / $cols)
    $ga.DrawImage($cellBmp, $c * $CellSize, $r * $CellSize, $CellSize, $CellSize)
    $cellBmp.Dispose()
}

# Wearable manifest: master sheet, grid, per-view cells (front, side, back), target atlas cells,
# fill ratio, mannequin-key flag, and rig socket. Socket MUST match the cosmetic def's `socket` in Core/Milestones.lua.
$WEARABLES = @(
    @{ id = "dungeon_crown";      sheet = "cosmetics_m1_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(0, 1, 2);    fill = 0.84; mannequin = $true;  socket = "crown" },
    @{ id = "tavern_scarf";       sheet = "tavern_scarf_master.png";   cols = 3; rows = 1; srcRow = 0; cells = @(4, 5, 6);    fill = 0.90; mannequin = $false; socket = "neck"  },
    @{ id = "winter_hat";         sheet = "cosmetics_m1_master.png";   cols = 3; rows = 3; srcRow = 1; cells = @(8, 9, 10);   fill = 0.86; mannequin = $true;  socket = "crown" },
    @{ id = "laurel_wreath";      sheet = "cosmetics_m1_master.png";   cols = 3; rows = 3; srcRow = 2; cells = @(12, 13, 14); fill = 0.86; mannequin = $true;  socket = "crown" },
    @{ id = "champion_halo";      sheet = "cosmetics_m2_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(16, 17, 18); fill = 0.84; mannequin = $true;  socket = "crown" },
    @{ id = "explorer_goggles";   sheet = "cosmetics_m2_master.png";   cols = 3; rows = 3; srcRow = 1; cells = @(20, 21, 22); fill = 0.86; mannequin = $true;  socket = "eyes"  },
    @{ id = "adventurer_cap";     sheet = "cosmetics_m2_master.png";   cols = 3; rows = 3; srcRow = 2; cells = @(24, 25, 26); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "angler_hat";         sheet = "cosmetics_m3_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(28, 29, 30); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "artisan_loupe";      sheet = "cosmetics_m3_master.png";   cols = 3; rows = 3; srcRow = 1; cells = @(32, 33, 34); fill = 0.86; mannequin = $true;  socket = "eyes"  },
    @{ id = "kobold_candle";      sheet = "cosmetics_m3_master.png";   cols = 3; rows = 3; srcRow = 2; cells = @(36, 37, 38); fill = 0.88; mannequin = $true;  socket = "crown"; sideRotateDeg = -6.0 },
    @{ id = "elder_starlight";    sheet = "cosmetics_m4_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(40, 41, 42); fill = 0.86; mannequin = $true;  socket = "crown" },
    @{ id = "legend_solar_crown"; sheet = "cosmetics_m4_master.png";   cols = 3; rows = 3; srcRow = 1; cells = @(44, 45, 46); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "paper_partyhat";     sheet = "cosmetics_m4_master.png";   cols = 3; rows = 3; srcRow = 2; cells = @(48, 49, 50); fill = 0.84; mannequin = $true;  socket = "crown" },
    @{ id = "brewfest_hat";       sheet = "cosmetics_m5_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(52, 53, 54); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "gear_tank";          sheet = "cosmetics_m5_master.png";   cols = 3; rows = 3; srcRow = 1; cells = @(56, 57, 58); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "gear_healer";        sheet = "cosmetics_m5_master.png";   cols = 3; rows = 3; srcRow = 2; cells = @(60, 61, 62); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "gear_caster";        sheet = "cosmetics_m6_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(64, 65, 66); fill = 0.90; mannequin = $true;  socket = "crown"; flipBackX = $true },
    @{ id = "gear_hunter";        sheet = "cosmetics_m6_master.png";   cols = 3; rows = 3; srcRow = 1; cells = @(68, 69, 70); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "gear_dualwield";     sheet = "cosmetics_m6_master.png";   cols = 3; rows = 3; srcRow = 2; cells = @(72, 73, 74); fill = 0.86; mannequin = $true;  socket = "crown" },
    @{ id = "gear_twohand";       sheet = "cosmetics_m7_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(76, 77, 78); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "firelord_helm";       sheet = "cosmetics_m8_master.png";   cols = 3; rows = 3; srcRow = 0; cells = @(80, 81, 82); fill = 0.90; mannequin = $true;  socket = "crown" },
    @{ id = "pumpkin_hat";         sheet = "cosmetics_m8_master.png";   cols = 3; rows = 3; srcRow = 1; cells = @(84, 85, 86); fill = 0.88; mannequin = $true;  socket = "crown"; ayBias = -0.14 },
    @{ id = "brewfest_alpine_hat"; sheet = "cosmetics_m8_master.png";   cols = 3; rows = 3; srcRow = 2; cells = @(88, 89, 90); fill = 0.88; mannequin = $true;  socket = "crown" },
    @{ id = "lunar_jade_medallion"; sheet = "lunar_jade_medallion_master.png"; cols = 3; rows = 1; srcRow = 0; cells = @(92, 93, 94); fill = 0.72; mannequin = $false; socket = "neck" }
)

foreach ($w in $WEARABLES) {
    $sheetPath = Join-Path $cosDir $w.sheet
    if (-not (Test-Path -LiteralPath $sheetPath -PathType Leaf)) {
        $ga.Dispose(); $atlas.Dispose()
        throw "Missing required wearable master sheet for '$($w.id)': $sheetPath"
    }
}

$loaded = @{}
$packed = @()
try {
    foreach ($w in $WEARABLES) {
        $sheetPath = Join-Path $cosDir $w.sheet
        if (-not $loaded.ContainsKey($sheetPath)) {
            $loaded[$sheetPath] = [System.Drawing.Bitmap]::new($sheetPath)
        }
        $src = $loaded[$sheetPath]
        if ($w.mannequin) {
            # Extract all 3 views with exact mannequin skull/eye registration and a shared uniform scale across Front/Side/Back
            $parts = @()
            $axArr = @(0.0, 0.0, 0.0)
            $ayArr = @(0.0, 0.0, 0.0)
            $scales = @(0.0, 0.0, 0.0)
            try {
                $sideRot  = if ($w.ContainsKey("sideRotateDeg")) { [float]$w.sideRotateDeg } else { 0.0 }
                $flipBack = $w.ContainsKey("flipBackX") -and [bool]$w.flipBackX
                $ayBias   = if ($w.ContainsKey("ayBias")) { [double]$w.ayBias } else { 0.0 }
                for ($i = 0; $i -lt 3; $i++) {
                    [float]$ax = 0.0; [float]$ay = 0.0
                    $p = [StorybookMannequinKeyer]::ExtractMannequinCell($src, $i, $w.srcRow, $w.cols, $w.rows, $w.socket, ($i -eq 1), [ref]$ax, [ref]$ay, 6, $sideRot)
                    if ($flipBack -and $i -eq 2) {
                        $p.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX)
                        $ax = [float]$p.Width - $ax
                    }
                    if ($ayBias -ne 0.0) {
                        $ay = [float]([double]$ay + ($p.Height * $ayBias))
                    }
                    $parts += $p
                    $axArr[$i] = [double]$ax
                    $ayArr[$i] = [double]$ay
                    $scales[$i] = Get-AnchoredScale $p ([double]$ax) ([double]$ay) $w.fill $w.socket
                }
                $uniformScale = [Math]::Min($scales[0], [Math]::Min($scales[1], $scales[2]))
                for ($i = 0; $i -lt 3; $i++) {
                    # On Back view (col 2) of eyewear straps (`eyes` socket), scale 0.78x slightly tighter so the
                    # rear buckle strap hugs the narrower back-of-head silhouette without overhanging into air
                    $cellSc = if ($w.socket -eq "eyes" -and $i -eq 2) { $uniformScale * 0.78 } else { $uniformScale }
                    Stamp-AnchoredCell $parts[$i] $w.cells[$i] $axArr[$i] $ayArr[$i] $cellSc $w.socket
                }
            } finally {
                foreach ($p in $parts) { if ($null -ne $p) { $p.Dispose() } }
            }
        } else {
            for ($i = 0; $i -lt 3; $i++) {
                $part = [StorybookCutoutBaker]::ExtractMagentaCell($src, $i, $w.srcRow, $w.cols, $w.rows, 6)
                try { Stamp-CosmeticCell $part $w.cells[$i] $w.fill $w.socket } finally { $part.Dispose() }
            }
        }
        $packed += ("{0}[{1}]({2})" -f $w.id, $w.socket, ($w.cells -join ","))
    }
} finally {
    foreach ($bmp in $loaded.Values) { $bmp.Dispose() }
}

$ga.Dispose()

if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($atlas, $cols, $rows, $CellSize, $GutterPx)) {
    $atlas.Dispose()
    throw "Transparent gutter verification failed on cosmetics_storybook.tga!"
}

[StorybookCutoutBaker]::SaveTgaRle10($atlas, $outPath)
$atlas.Dispose()

$kb = [Math]::Round((Get-Item -LiteralPath $outPath).Length / 1024.0, 1)
Write-Host ("Packed Storybook cosmetics [{0}] -> {1} ({2} KB, {3}x{4} of {5}px, {6}px transparent gutter, canonical rims crown={7} eyes={8} neck={9} hull={10})" -f ($packed -join ", "), $outPath, $kb, $cols, $rows, $CellSize, $GutterPx, $CANONICAL_RIM.crown, $CANONICAL_RIM.eyes, $CANONICAL_RIM.neck, $CANONICAL_RIM.hull) -ForegroundColor Green
