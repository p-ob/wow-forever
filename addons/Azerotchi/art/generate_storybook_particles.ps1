<#
.SYNOPSIS
    Generates the Storybook atmospheric & weather particle atlas at
    addons/Azerotchi/src/Textures/particles_storybook.tga (4x4 grid of 64x64 cells,
    256x256 RLE Type-10 TGA, 2px transparent gutters, LINEAR-filtered painterly RGBA).
.DESCRIPTION
    Replaces legacy pixel-era SetColorTexture rectangles in UI/SkyRenderer.lua with soft,
    feathered, painterly atmospheric sprites designed for runtime SetVertexColor tinting:
      0: raindrop        (slanted painterly teardrop streak matching down-left rain fall)
      1: snowflake       (delicate 6-pointed soft crystalline snowflake)
      2: snow_puff       (soft round snow flurry puff)
      3: wind_wisp       (tapered arched wind/sandstorm dust streak)
      4: cloud_1         (billowy gouache cumulus cloudlet with sunlit top & soft base)
      5: cloud_2         (wispy elongated high-altitude cirrus cloudlet)
      6: smoke_puff      (organic billowing chimney smoke puff)
      7: soft_glow       (smooth radial glow orb for fireflies, embers, wisps & sun halo)
      8: star            (twinkling 4-pointed storybook star)
      9: bubble          (translucent glossy underwater air bubble with specular highlight)
     10: water_glint     (soft tapered water-reflection shimmer)
     11: butterfly_open  (delicate painted butterfly, wings spread)
     12: butterfly_closed (delicate painted butterfly, wings raised mid-flap)
#>
[CmdletBinding()]
param(
    [int]$CellSize = 64,
    [int]$GutterPx = 2,
    [string]$PreviewPng
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

$artDir = $PSScriptRoot
$bakerPath = Join-Path $artDir "bake_storybook_sheet.ps1"
if (-not ("StorybookCutoutBaker" -as [type])) {
    & $bakerPath -SelfTest | Out-Null
}

if (-not ("StorybookParticlePainter" -as [type])) {
    Add-Type -ReferencedAssemblies @("System.Drawing") -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class StorybookParticlePainter
{
    private static double Clamp01(double v) { return v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v); }

    private static double Smoothstep(double edge0, double edge1, double x)
    {
        double t = Clamp01((x - edge0) / (edge1 - edge0));
        return t * t * (3.0 - 2.0 * t);
    }

    private static double Lerp(double a, double b, double t) { return a + (b - a) * t; }

    // Smooth value noise for subtle painterly gouache edge variation
    private static double Hash2(int x, int y)
    {
        int n = x * 374761393 + y * 668265263;
        n = (n ^ (n >> 13)) * 1274126177;
        return ((n ^ (n >> 16)) & 0x7fffffff) / 2147483647.0;
    }

    private static double ValueNoise(double x, double y)
    {
        int xi = (int)Math.Floor(x);
        int yi = (int)Math.Floor(y);
        double xf = x - xi;
        double yf = y - yi;
        double u = xf * xf * (3.0 - 2.0 * xf);
        double v = yf * yf * (3.0 - 2.0 * yf);
        double a = Hash2(xi, yi);
        double b = Hash2(xi + 1, yi);
        double c = Hash2(xi, yi + 1);
        double d = Hash2(xi + 1, yi + 1);
        return Lerp(Lerp(a, b, u), Lerp(c, d, u), v);
    }

    private static double Fbm(double x, double y)
    {
        return 0.65 * ValueNoise(x, y) + 0.35 * ValueNoise(x * 2.13 + 7.1, y * 2.13 - 3.7);
    }

    private static void SetPixelPremulBlend(byte[] buf, int stride, int x, int y, double r, double g, double b, double a)
    {
        a = Clamp01(a);
        if (a <= 0.001) return;
        int idx = y * stride + x * 4;
        buf[idx + 0] = (byte)Math.Round(Clamp01(b) * 255.0);
        buf[idx + 1] = (byte)Math.Round(Clamp01(g) * 255.0);
        buf[idx + 2] = (byte)Math.Round(Clamp01(r) * 255.0);
        buf[idx + 3] = (byte)Math.Round(a * 255.0);
    }

    // Cell 0: Slanted painterly raindrop streak (falling down-left ~14 deg, tilted '/' to match velocity)
    private static void PaintRaindrop(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        // Rotate coordinates by -14 degrees so top-right -> bottom-left streak aligns with local Y
        double ang = -14.0 * Math.PI / 180.0;
        double ca = Math.Cos(ang), sa = Math.Sin(ang);
        double lx = nx * ca - ny * sa;
        double ly = nx * sa + ny * ca;

        // Vertical span [-0.84 .. +0.78]: top is delicate fading tail, bottom is plump glistening teardrop
        double t = Clamp01((ly + 0.84) / 1.62);
        double tipRound = 1.0 - Smoothstep(0.76, 1.0, t);
        double tailGrow = Math.Pow(t, 0.78);
        double halfW = (0.032 + 0.125 * tailGrow) * Math.Pow(tipRound, 0.44);

        double dx = Math.Abs(lx);
        double core = 1.0 - Smoothstep(halfW * 0.22, halfW * 1.25 + 0.028, dx);
        double topFade = Smoothstep(-0.86, -0.22, ly);
        double botFade = 1.0 - Smoothstep(0.68, 0.84, ly);
        double alpha = core * topFade * botFade;

        // Subtle glistening specular highlight toward lower-center of the drop
        double specDist = Math.Sqrt(Math.Pow((lx + 0.015) / 0.065, 2) + Math.Pow((ly - 0.38) / 0.22, 2));
        double spec = (1.0 - Smoothstep(0.0, 1.0, specDist)) * 0.40;

        r = Lerp(0.84, 1.0, Clamp01(0.45 + 0.45 * t + spec));
        g = Lerp(0.92, 1.0, Clamp01(0.55 + 0.40 * t + spec));
        b = 1.0;
        a = Clamp01(alpha * (0.48 + 0.52 * t));
    }

    // Cell 1: Delicate 6-pointed soft painterly snowflake
    private static void PaintSnowflake(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double dist = Math.Sqrt(nx * nx + ny * ny);
        double ang = Math.Atan2(ny, nx);
        // Fold into 60-degree wedge [-pi/6 .. +pi/6]
        double sector = Math.PI / 3.0;
        double aFold = Math.Abs(((ang + Math.PI) % sector) - sector * 0.5);
        double rx = dist * Math.Cos(aFold); // along arm
        double ry = dist * Math.Sin(aFold); // perpendicular to arm

        // Main crystal arm
        double armW = Lerp(0.11, 0.045, Clamp01(rx / 0.76));
        double arm = (1.0 - Smoothstep(armW * 0.45, armW * 1.45, ry)) * (1.0 - Smoothstep(0.62, 0.80, rx));

        // Two pairs of delicate angled side-twigs along each arm
        double twig = 0.0;
        double[] branchPos = { 0.34, 0.56 };
        double[] branchLen = { 0.24, 0.16 };
        for (int i = 0; i < branchPos.Length; i++)
        {
            double bx = rx - branchPos[i];
            double by = ry;
            // Branch projects at 55 deg from main arm
            double ca = Math.Cos(0.96), sa = Math.Sin(0.96);
            double u = bx * ca + by * sa;
            double v = Math.Abs(-bx * sa + by * ca);
            if (u >= -0.02)
            {
                double tMask = (1.0 - Smoothstep(0.028, 0.075, v)) * (1.0 - Smoothstep(branchLen[i] * 0.7, branchLen[i] * 1.15, u)) * Smoothstep(-0.02, 0.03, u);
                if (tMask > twig) twig = tMask;
            }
        }

        // Soft glowing core halo
        double core = 1.0 - Smoothstep(0.05, 0.34, dist);
        double outerGlow = (1.0 - Smoothstep(0.10, 0.82, dist)) * 0.28;
        double shape = Math.Max(Math.Max(arm, twig * 0.90), core);
        double alpha = Clamp01(shape * 0.92 + outerGlow);

        r = Lerp(0.90, 1.0, Clamp01(core + shape * 0.6));
        g = Lerp(0.95, 1.0, Clamp01(core + shape * 0.7));
        b = 1.0;
        a = alpha * (1.0 - Smoothstep(0.78, 0.92, dist));
    }

    // Cell 2: Soft organic snow flurry puff
    private static void PaintSnowPuff(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double dist = Math.Sqrt(nx * nx + ny * ny);
        double wobble = (Fbm(nx * 2.6 + 3.1, ny * 2.6 - 1.4) - 0.5) * 0.14;
        double d = dist + wobble;
        double alpha = Math.Pow(1.0 - Smoothstep(0.05, 0.80, d), 1.35);
        r = 0.97; g = 0.99; b = 1.0;
        a = alpha;
    }

    // Cell 3: Sleek, sweeping painterly wind / sandstorm streak (bright sunlit core, silky feathered ends)
    private static void PaintWindWisp(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        // Gentle horizontal wind stream (slight natural sweep, no tall arch)
        double waveY = 0.05 * Math.Sin(nx * Math.PI * 0.95);
        double dy1 = Math.Abs(ny - waveY);
        double dy2 = Math.Abs(ny - (waveY + 0.19));

        double xTaper = 1.0 - Smoothstep(0.08, 0.90, Math.Abs(nx));
        double w1 = 0.03 + 0.13 * Math.Pow(xTaper, 0.75);
        double strand1 = (1.0 - Smoothstep(w1 * 0.22, w1 * 1.45, dy1)) * Math.Pow(xTaper, 0.55);

        // Secondary delicate companion dust filament
        double xTaper2 = 1.0 - Smoothstep(0.05, 0.76, Math.Abs(nx + 0.12));
        double w2 = 0.02 + 0.075 * Math.Pow(xTaper2, 0.85);
        double strand2 = (1.0 - Smoothstep(w2 * 0.20, w2 * 1.50, dy2)) * Math.Pow(xTaper2, 0.7) * 0.58;

        double grain = 0.84 + 0.16 * Fbm(nx * 5.0 + 1.2, ny * 7.0 - 2.3);
        double alpha = Clamp01((strand1 + strand2) * grain);

        double core = Clamp01(strand1 * 1.05);
        r = Lerp(0.95, 1.0, core);
        g = Lerp(0.92, 0.99, core);
        b = Lerp(0.86, 0.96, core);
        a = Clamp01(alpha * 0.95);
    }

    // Cell 4: Billowy painted gouache cumulus cloudlet (metaball-blended with soft feathered base)
    private static void PaintCloud1(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double[,] puffs = {
            { -0.44,  0.10, 0.34, 0.24, 0.85 },
            { -0.18, -0.08, 0.42, 0.36, 1.00 },
            {  0.14, -0.14, 0.44, 0.38, 1.05 },
            {  0.44,  0.08, 0.34, 0.24, 0.85 },
            {  0.00,  0.12, 0.64, 0.24, 0.90 },
        };
        double field = 0.0;
        for (int i = 0; i < puffs.GetLength(0); i++)
        {
            double dx = (nx - puffs[i, 0]) / puffs[i, 2];
            double dy = (ny - puffs[i, 1]) / puffs[i, 3];
            double d2 = dx * dx + dy * dy;
            double v = Math.Exp(-d2 * 1.9) * puffs[i, 4];
            field += v;
        }
        double tex = (Fbm(nx * 3.8 + 4.2, ny * 4.2 - 1.7) - 0.5) * 0.22;
        double baseSoft = 1.0 - Smoothstep(0.14, 0.44, ny);
        double edgeFade = 1.0 - Smoothstep(0.68, 0.92, Math.Max(Math.Abs(nx), Math.Abs(ny)));
        double alpha = Smoothstep(0.32, 1.05, field + tex * 0.65) * baseSoft * edgeFade;

        // Warm sunlit cream top, gentle soft cool-lavender gouache underside shading
        double topLight = Clamp01(0.62 - ny * 1.35 + tex * 0.45);
        r = Lerp(0.88, 1.00, topLight);
        g = Lerp(0.90, 0.99, topLight);
        b = Lerp(0.96, 0.97, topLight);
        a = Clamp01(alpha * 0.90);
    }

    // Cell 5: Wispy elongated high-altitude cirrus cloudlet (smoothly blended continuous wisp)
    private static void PaintCloud2(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double[,] puffs = {
            { -0.44,  0.05, 0.42, 0.19, 0.72 },
            { -0.10, -0.05, 0.52, 0.25, 1.00 },
            {  0.26, -0.01, 0.46, 0.22, 0.90 },
            {  0.50,  0.06, 0.34, 0.16, 0.62 },
            {  0.02,  0.06, 0.72, 0.16, 0.65 },
        };
        double field = 0.0;
        for (int i = 0; i < puffs.GetLength(0); i++)
        {
            double dx = (nx - puffs[i, 0]) / puffs[i, 2];
            double dy = (ny - puffs[i, 1]) / puffs[i, 3];
            double d2 = dx * dx + dy * dy;
            field += Math.Exp(-d2 * 1.85) * puffs[i, 4];
        }
        double tex = (Fbm(nx * 4.0 - 2.1, ny * 5.8 + 5.3) - 0.5) * 0.26;
        double edgeFade = 1.0 - Smoothstep(0.66, 0.93, Math.Abs(nx));
        double alpha = Smoothstep(0.36, 1.15, field + tex * 0.65) * edgeFade;

        double topLight = Clamp01(0.65 - ny * 1.5 + tex * 0.35);
        r = Lerp(0.90, 1.00, topLight);
        g = Lerp(0.92, 0.99, topLight);
        b = Lerp(0.97, 0.99, topLight);
        a = Clamp01(alpha * 0.84);
    }

    // Cell 6: Soft organic billowing chimney smoke puff (metaball-blended wisp)
    private static void PaintSmokePuff(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double[,] lobes = {
            { -0.16, -0.10, 0.44, 0.90 },
            {  0.18, -0.06, 0.42, 0.85 },
            { -0.06,  0.15, 0.42, 0.85 },
            {  0.14,  0.12, 0.36, 0.72 },
        };
        double field = 0.0;
        for (int i = 0; i < lobes.GetLength(0); i++)
        {
            double dx = (nx - lobes[i, 0]) / lobes[i, 2];
            double dy = (ny - lobes[i, 1]) / lobes[i, 2];
            field += Math.Exp(-(dx * dx + dy * dy) * 1.8) * lobes[i, 3];
        }
        double tex = (Fbm(nx * 3.5 + 8.1, ny * 3.5 + 2.4) - 0.5) * 0.26;
        double dist = Math.Sqrt(nx * nx + ny * ny);
        double edgeFade = 1.0 - Smoothstep(0.56, 0.88, dist);
        double alpha = Clamp01(Smoothstep(0.32, 1.25, field + tex * 0.6) * edgeFade);

        double shade = Clamp01(0.66 - (nx * 0.25 + ny * 0.45));
        r = Lerp(0.86, 0.99, shade);
        g = Lerp(0.88, 0.99, shade);
        b = Lerp(0.92, 1.00, shade);
        a = alpha * 0.84;
    }

    // Cell 7: Ultra-smooth radial glow orb (fireflies, embers, wisps, pollen, desert sun halo)
    private static void PaintSoftGlow(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double dist = Math.Sqrt(nx * nx + ny * ny);
        double t = Clamp01(1.0 - dist / 0.88);
        double halo = Math.Pow(t, 2.35);
        double core = Math.Pow(Clamp01(1.0 - dist / 0.36), 1.8) * 0.65;
        double alpha = Clamp01(halo + core);
        r = 1.0; g = 1.0; b = 1.0;
        a = alpha;
    }

    // Cell 8: Twinkling 4-pointed storybook star
    private static void PaintStar(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double dist = Math.Sqrt(nx * nx + ny * ny);
        double ax = Math.Abs(nx), ay = Math.Abs(ny);
        // 4 tapered cardinal rays
        double rayX = (1.0 - Smoothstep(0.02, 0.16 * (1.0 - Clamp01(ax / 0.86)) + 0.025, ay)) * (1.0 - Smoothstep(0.05, 0.86, ax));
        double rayY = (1.0 - Smoothstep(0.02, 0.16 * (1.0 - Clamp01(ay / 0.86)) + 0.025, ax)) * (1.0 - Smoothstep(0.05, 0.86, ay));
        // Subtle 45-degree inner sparkle
        double d1 = Math.Abs(nx + ny) * 0.7071;
        double d2 = Math.Abs(nx - ny) * 0.7071;
        double diag = Math.Max(
            (1.0 - Smoothstep(0.015, 0.07, d1)) * (1.0 - Smoothstep(0.0, 0.34, dist)),
            (1.0 - Smoothstep(0.015, 0.07, d2)) * (1.0 - Smoothstep(0.0, 0.34, dist))
        ) * 0.55;
        double core = Math.Pow(Clamp01(1.0 - dist / 0.32), 1.7);
        double glow = Math.Pow(Clamp01(1.0 - dist / 0.62), 2.5) * 0.32;

        double alpha = Clamp01(Math.Max(Math.Max(rayX, rayY), Math.Max(diag, core)) + glow);
        r = 1.0; g = 1.0; b = 1.0;
        a = alpha * (1.0 - Smoothstep(0.80, 0.92, dist));
    }

    // Cell 9: Translucent glossy underwater air bubble
    private static void PaintBubble(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double dist = Math.Sqrt(nx * nx + ny * ny);
        double outside = 1.0 - Smoothstep(0.74, 0.84, dist);
        // Luminous rim ring
        double rim = Smoothstep(0.46, 0.74, dist) * outside;
        // Soft airy translucent body
        double body = 0.18 * outside;
        // Upper-left specular crescent highlight
        double sx = (nx + 0.28) / 0.22;
        double sy = (ny + 0.28) / 0.16;
        double ang = -Math.PI * 0.25;
        double rsx = sx * Math.Cos(ang) - sy * Math.Sin(ang);
        double rsy = sx * Math.Sin(ang) + sy * Math.Cos(ang);
        double spec1 = 1.0 - Smoothstep(0.25, 1.05, Math.Sqrt(rsx * rsx + rsy * rsy));
        // Tiny bottom-right bounce glint
        double bDist = Math.Sqrt(Math.Pow((nx - 0.30) / 0.14, 2) + Math.Pow((ny - 0.32) / 0.12, 2));
        double spec2 = (1.0 - Smoothstep(0.2, 1.0, bDist)) * 0.45;

        double alpha = Clamp01(body + rim * 0.78 + spec1 * 0.95 + spec2 * 0.55) * outside;
        double bright = Clamp01(0.72 + rim * 0.20 + spec1 * 0.35 + spec2 * 0.20);
        r = Lerp(0.82, 1.0, bright);
        g = Lerp(0.95, 1.0, bright);
        b = 1.0;
        a = alpha;
    }

    // Cell 10: Soft tapered water-reflection shimmer
    private static void PaintWaterGlint(double nx, double ny, out double r, out double g, out double b, out double a)
    {
        double xFade = 1.0 - Smoothstep(0.08, 0.86, Math.Abs(nx));
        double halfH = 0.03 + 0.20 * Math.Pow(xFade, 1.15);
        double yMask = 1.0 - Smoothstep(halfH * 0.22, halfH * 1.25, Math.Abs(ny));
        // Secondary subtle offset sparkle bar
        double xFade2 = 1.0 - Smoothstep(0.05, 0.54, Math.Abs(nx - 0.12));
        double yMask2 = (1.0 - Smoothstep(0.02, 0.085, Math.Abs(ny - 0.19))) * xFade2 * 0.45;
        double core = Math.Pow(xFade, 1.8) * (1.0 - Smoothstep(0.0, 0.10, Math.Abs(ny)));

        double alpha = Clamp01(yMask * Math.Pow(xFade, 0.65) + yMask2);
        r = Lerp(0.86, 1.0, core);
        g = Lerp(0.95, 1.0, core);
        b = 1.0;
        a = alpha;
    }

    // Cells 11 & 12: Delicate painted storybook butterfly (wings spread vs wings raised)
    private static void PaintButterfly(double nx, double ny, bool closed, out double r, out double g, out double b, out double a)
    {
        double ax = Math.Abs(nx);
        double wingScaleX = closed ? 0.52 : 1.0;
        double ux = ax / wingScaleX;

        // Upper forewing (rounded teardrop angled slightly up-outward)
        double fx = (ux - 0.36) / 0.38;
        double fy = (ny + (closed ? 0.24 : 0.14)) / (closed ? 0.42 : 0.34);
        double ang = closed ? -0.45 : -0.22;
        double rfx = fx * Math.Cos(ang) - fy * Math.Sin(ang);
        double rfy = fx * Math.Sin(ang) + fy * Math.Cos(ang);
        double fore = 1.0 - Smoothstep(0.55, 1.02, Math.Sqrt(rfx * rfx + rfy * rfy));

        // Lower hindwing (smaller rounded lobe)
        double hx = (ux - 0.26) / 0.28;
        double hy = (ny - (closed ? 0.10 : 0.22)) / (closed ? 0.26 : 0.28);
        double hind = 1.0 - Smoothstep(0.50, 1.02, Math.Sqrt(hx * hx + hy * hy));

        // Delicate slender body down the center
        double body = (1.0 - Smoothstep(0.035, 0.085, ax)) * (1.0 - Smoothstep(0.28, 0.42, Math.Abs(ny - 0.02)));

        double wing = Math.Max(fore, hind) * Smoothstep(0.02, 0.12, ax);
        double alpha = Clamp01(Math.Max(wing, body));

        // Soft wing luminance: brighter pastel wing interior, warm subtle body contrast
        double wingGlow = Clamp01(0.78 + 0.22 * (1.0 - Math.Min(1.0, Math.Sqrt(rfx * rfx + rfy * rfy))));
        double isBody = Clamp01(body * 1.2);
        r = Lerp(wingGlow, 0.52, isBody);
        g = Lerp(wingGlow * 0.98, 0.46, isBody);
        b = Lerp(wingGlow * 0.95, 0.40, isBody);
        a = alpha;
    }

    public static Bitmap GenerateAtlas(int cols, int rows, int cellSize, int gutterPx)
    {
        int w = cols * cellSize;
        int h = rows * cellSize;
        var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        var bd = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        byte[] buf = new byte[bd.Stride * h];

        int inner = cellSize - 2 * gutterPx;
        double halfInner = inner * 0.5;

        for (int idx = 0; idx < 13; idx++)
        {
            int col = idx % cols;
            int row = idx / cols;
            int x0 = col * cellSize;
            int y0 = row * cellSize;

            for (int ly = gutterPx; ly < cellSize - gutterPx; ly++)
            {
                double ny = ((ly - gutterPx + 0.5) - halfInner) / halfInner;
                for (int lx = gutterPx; lx < cellSize - gutterPx; lx++)
                {
                    double nx = ((lx - gutterPx + 0.5) - halfInner) / halfInner;
                    double r = 1, g = 1, b = 1, a = 0;
                    switch (idx)
                    {
                        case 0:  PaintRaindrop(nx, ny, out r, out g, out b, out a); break;
                        case 1:  PaintSnowflake(nx, ny, out r, out g, out b, out a); break;
                        case 2:  PaintSnowPuff(nx, ny, out r, out g, out b, out a); break;
                        case 3:  PaintWindWisp(nx, ny, out r, out g, out b, out a); break;
                        case 4:  PaintCloud1(nx, ny, out r, out g, out b, out a); break;
                        case 5:  PaintCloud2(nx, ny, out r, out g, out b, out a); break;
                        case 6:  PaintSmokePuff(nx, ny, out r, out g, out b, out a); break;
                        case 7:  PaintSoftGlow(nx, ny, out r, out g, out b, out a); break;
                        case 8:  PaintStar(nx, ny, out r, out g, out b, out a); break;
                        case 9:  PaintBubble(nx, ny, out r, out g, out b, out a); break;
                        case 10: PaintWaterGlint(nx, ny, out r, out g, out b, out a); break;
                        case 11: PaintButterfly(nx, ny, false, out r, out g, out b, out a); break;
                        case 12: PaintButterfly(nx, ny, true, out r, out g, out b, out a); break;
                    }
                    SetPixelPremulBlend(buf, bd.Stride, x0 + lx, y0 + ly, r, g, b, a);
                }
            }
        }

        Marshal.Copy(buf, 0, bd.Scan0, buf.Length);
        bmp.UnlockBits(bd);
        return bmp;
    }
}
'@
}

$cols = 4
$rows = 4
$outPath = Join-Path (Join-Path (Split-Path -Parent $artDir) "src\Textures") "particles_storybook.tga"

$atlas = [StorybookParticlePainter]::GenerateAtlas($cols, $rows, $CellSize, $GutterPx)
try {
    if (-not [StorybookCutoutBaker]::VerifyCellGuttersTransparent($atlas, $cols, $rows, $CellSize, $GutterPx)) {
        throw "Transparent gutter verification failed on particles_storybook.tga!"
    }
    [StorybookCutoutBaker]::SaveTgaRle10($atlas, $outPath)

    if ($PreviewPng) {
        $previewDir = Split-Path -Parent $PreviewPng
        if ($previewDir -and -not (Test-Path -LiteralPath $previewDir)) {
            New-Item -ItemType Directory -Path $previewDir -Force | Out-Null
        }
        # Save dark-slate checkerboard preview so white/feathered alpha particles are clearly visible
        $pv = [System.Drawing.Bitmap]::new($atlas.Width * 2, $atlas.Height * 2, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($pv)
        $g.Clear([System.Drawing.Color]::FromArgb(255, 28, 38, 54))
        $gridPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(70, 255, 255, 255), 1)
        for ($i = 1; $i -lt $cols; $i++) { $g.DrawLine($gridPen, $i * $CellSize * 2, 0, $i * $CellSize * 2, $pv.Height) }
        for ($i = 1; $i -lt $rows; $i++) { $g.DrawLine($gridPen, 0, $i * $CellSize * 2, $pv.Width, $i * $CellSize * 2) }
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.DrawImage($atlas, 0, 0, $pv.Width, $pv.Height)
        $gridPen.Dispose()
        $g.Dispose()
        $pv.Save($PreviewPng, [System.Drawing.Imaging.ImageFormat]::Png)
        $pv.Dispose()
    }
} finally {
    $atlas.Dispose()
}

$kb = [Math]::Round((Get-Item -LiteralPath $outPath).Length / 1024.0, 1)
Write-Host ("Generated 13 Storybook atmosphere particles -> {0} ({1} KB, {2}x{3} of {4}px, {5}px transparent gutter)" -f $outPath, $kb, $cols, $rows, $CellSize, $GutterPx) -ForegroundColor Green
