<#
.SYNOPSIS
    Slices the 9 Nano Banana 3x3 pixel-art master sheets in addons/Azerotchi/art/milestone_icons/
    into alpha-masked 64x64 cells and packs all 79 bespoke milestone icons into:
      - addons/Azerotchi/src/Textures/milestone_icons.tga (1024x512, 16x8 cells of 64x64)
      - addons/Azerotchi/art/gallery/37-milestone-icons-sheet.png (preview contact sheet)
#>

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class MilestoneAtlasBuilder {
    static bool IsMagenta(byte r, byte g, byte b) {
        return r > 140 && b > 140 && g < 115 && (r - g) > 60 && (b - g) > 60;
    }

    public static Bitmap ExtractIcon(Bitmap src, int cx, int cy, int cw, int ch, int targetSize) {
        var cell = new Bitmap(cw, ch, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(cell)) {
            g.DrawImage(src, new Rectangle(0, 0, cw, ch), new Rectangle(cx, cy, cw, ch), GraphicsUnit.Pixel);
        }

        var rect = new Rectangle(0, 0, cw, ch);
        var bd = cell.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        int len = bd.Stride * ch;
        byte[] buf = new byte[len];
        Marshal.Copy(bd.Scan0, buf, 0, len);

        bool[] visited = new bool[cw * ch];
        var q = new Queue<int>();

        Action<int, int> trySeed = (x, y) => {
            int p = y * cw + x;
            if (visited[p]) return;
            int idx = y * bd.Stride + x * 4;
            if (IsMagenta(buf[idx + 2], buf[idx + 1], buf[idx])) {
                visited[p] = true;
                q.Enqueue(p);
            }
        };

        for (int x = 0; x < cw; x++) { trySeed(x, 0); trySeed(x, ch - 1); }
        for (int y = 0; y < ch; y++) { trySeed(0, y); trySeed(cw - 1, y); }

        int[] dx = { -1, 1, 0, 0 };
        int[] dy = { 0, 0, -1, 1 };
        while (q.Count > 0) {
            int p = q.Dequeue();
            int x = p % cw, y = p / cw;
            int idx = y * bd.Stride + x * 4;
            buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
            for (int d = 0; d < 4; d++) {
                int nx = x + dx[d], ny = y + dy[d];
                if (nx >= 0 && nx < cw && ny >= 0 && ny < ch) {
                    int np = ny * cw + nx;
                    if (!visited[np]) {
                        int nidx = ny * bd.Stride + nx * 4;
                        if (IsMagenta(buf[nidx + 2], buf[nidx + 1], buf[nidx])) {
                            visited[np] = true;
                            q.Enqueue(np);
                        }
                    }
                }
            }
        }

        // Remove interior enclosed bright magenta holes + despilling 2px edge fringe
        int minX = cw, minY = ch, maxX = 0, maxY = 0;
        for (int pass = 0; pass < 2; pass++) {
            for (int y = 0; y < ch; y++) {
                for (int x = 0; x < cw; x++) {
                    int idx = y * bd.Stride + x * 4;
                    byte b = buf[idx], g = buf[idx + 1], r = buf[idx + 2], a = buf[idx + 3];
                    if (a == 0) continue;
                    if (pass == 0 && r > 175 && b > 175 && g < 85 && (r - g) > 85 && (b - g) > 85) {
                        buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                        continue;
                    }
                    bool nearTrans = false;
                    for (int d = 0; d < 4; d++) {
                        int nx = x + dx[d], ny = y + dy[d];
                        if (nx >= 0 && nx < cw && ny >= 0 && ny < ch) {
                            if (buf[ny * bd.Stride + nx * 4 + 3] == 0) { nearTrans = true; break; }
                        }
                    }
                    if (nearTrans && r > 110 && b > 110 && g < 100 && (r - g) > 35 && (b - g) > 35) {
                        buf[idx] = buf[idx + 1] = buf[idx + 2] = buf[idx + 3] = 0;
                        continue;
                    }
                }
            }
        }

        for (int y = 0; y < ch; y++) {
            for (int x = 0; x < cw; x++) {
                int idx = y * bd.Stride + x * 4;
                if (buf[idx + 3] > 0) {
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                }
            }
        }

        Marshal.Copy(buf, 0, bd.Scan0, len);
        cell.UnlockBits(bd);

        int bw = Math.Max(1, maxX - minX + 1);
        int bh = Math.Max(1, maxY - minY + 1);
        int pad = Math.Max(2, (int)(targetSize * 0.05));
        int avail = targetSize - pad * 2;
        double scale = Math.Min((double)avail / bw, (double)avail / bh);
        int dw = Math.Max(1, (int)Math.Round(bw * scale));
        int dh = Math.Max(1, (int)Math.Round(bh * scale));
        int ox = (targetSize - dw) / 2;
        int oy = (targetSize - dh) / 2;

        var outBmp = new Bitmap(targetSize, targetSize, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(outBmp)) {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.Clear(Color.Transparent);
            g.DrawImage(cell, new Rectangle(ox, oy, dw, dh), new Rectangle(minX, minY, bw, bh), GraphicsUnit.Pixel);
        }
        cell.Dispose();
        return outBmp;
    }

    public static void WriteTGA(Bitmap bmp, string outPath) {
        int w = bmp.Width;
        int h = bmp.Height;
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
        header[16] = 32;   // 32-bit BGRA
        header[17] = 0x08; // 8 alpha bits, bottom-left origin

        byte[] pixels = new byte[w * h * 4];
        int p = 0;
        for (int y = h - 1; y >= 0; y--) {
            int rowOff = y * bd.Stride;
            for (int x = 0; x < w; x++) {
                int s = rowOff + x * 4;
                pixels[p++] = src[s];     // B
                pixels[p++] = src[s + 1]; // G
                pixels[p++] = src[s + 2]; // R
                pixels[p++] = src[s + 3]; // A
            }
        }

        using (var fs = new FileStream(outPath, FileMode.Create, FileAccess.Write)) {
            fs.Write(header, 0, header.Length);
            fs.Write(pixels, 0, pixels.Length);
        }
    }
}
"@

$artDir = Join-Path $PSScriptRoot "milestone_icons"
$texPath = Join-Path $PSScriptRoot "..\src\Textures\milestone_icons.tga"
$galleryPath = Join-Path $PSScriptRoot "gallery\37-milestone-icons-sheet.png"

# Map each (batchFile, row0, col0) -> exact target cell index (0..78) matching Assets.MILESTONE_ICON_CELLS
$mapping = @(
    # Batch 1: Classic Bosses (cells 49..57)
    @{ f = "batch1_bosses.jpg"; r = 0; c = 0; cell = 49 } # boss_vancleef
    @{ f = "batch1_bosses.jpg"; r = 0; c = 1; cell = 50 } # boss_whitemane
    @{ f = "batch1_bosses.jpg"; r = 0; c = 2; cell = 51 } # boss_thermaplugg
    @{ f = "batch1_bosses.jpg"; r = 1; c = 0; cell = 52 } # boss_thaurissan
    @{ f = "batch1_bosses.jpg"; r = 1; c = 1; cell = 53 } # boss_rivendare
    @{ f = "batch1_bosses.jpg"; r = 1; c = 2; cell = 54 } # boss_hakkar
    @{ f = "batch1_bosses.jpg"; r = 2; c = 0; cell = 55 } # boss_nefarian
    @{ f = "batch1_bosses.jpg"; r = 2; c = 1; cell = 56 } # boss_cthun
    @{ f = "batch1_bosses.jpg"; r = 2; c = 2; cell = 57 } # boss_kelthuzad

    # Batch 2: Mischief & Travel
    @{ f = "batch2_mischief_travel.jpg"; r = 0; c = 0; cell = 0  } # personal_space
    @{ f = "batch2_mischief_travel.jpg"; r = 0; c = 1; cell = 1  } # gravity_check
    @{ f = "batch2_mischief_travel.jpg"; r = 0; c = 2; cell = 2  } # spirit_healer
    @{ f = "batch2_mischief_travel.jpg"; r = 1; c = 0; cell = 3  } # are_we_there_yet
    @{ f = "batch2_mischief_travel.jpg"; r = 1; c = 1; cell = 4  } # second_breakfast
    @{ f = "batch2_mischief_travel.jpg"; r = 1; c = 2; cell = 71 } # afraid_of_heights
    @{ f = "batch2_mischief_travel.jpg"; r = 2; c = 0; cell = 70 } # spirit_regular
    @{ f = "batch2_mischief_travel.jpg"; r = 2; c = 1; cell = 78 } # hitchhiker
    @{ f = "batch2_mischief_travel.jpg"; r = 2; c = 2; cell = 9  } # hearthbound

    # Batch 3: Care & Growth
    @{ f = "batch3_care_growth.jpg"; r = 0; c = 0; cell = 5  } # first_bite
    @{ f = "batch3_care_growth.jpg"; r = 0; c = 1; cell = 6  } # first_boop
    @{ f = "batch3_care_growth.jpg"; r = 0; c = 2; cell = 7  } # first_hatch
    @{ f = "batch3_care_growth.jpg"; r = 1; c = 0; cell = 43 } # first_nap
    @{ f = "batch3_care_growth.jpg"; r = 1; c = 1; cell = 44 } # nap_champion
    @{ f = "batch3_care_growth.jpg"; r = 1; c = 2; cell = 45 } # snack_provider
    @{ f = "batch3_care_growth.jpg"; r = 2; c = 0; cell = 46 } # snack_feast
    @{ f = "batch3_care_growth.jpg"; r = 2; c = 1; cell = 47 } # boop_buddy
    @{ f = "batch3_care_growth.jpg"; r = 2; c = 2; cell = 48 } # boop_legend

    # Batch 4: Menagerie, Roaming & Travel
    @{ f = "batch4_menagerie_roam.jpg"; r = 0; c = 0; cell = 22 } # serial_booper
    @{ f = "batch4_menagerie_roam.jpg"; r = 0; c = 1; cell = 17 } # menagerie_keeper
    @{ f = "batch4_menagerie_roam.jpg"; r = 0; c = 2; cell = 26 } # full_menagerie
    @{ f = "batch4_menagerie_roam.jpg"; r = 1; c = 0; cell = 8  } # free_range
    @{ f = "batch4_menagerie_roam.jpg"; r = 1; c = 1; cell = 62 } # roam_explorer
    @{ f = "batch4_menagerie_roam.jpg"; r = 1; c = 2; cell = 24 } # frequent_flyer
    @{ f = "batch4_menagerie_roam.jpg"; r = 2; c = 0; cell = 59 } # hearthstone_regular
    @{ f = "batch4_menagerie_roam.jpg"; r = 2; c = 1; cell = 60 } # sea_legs
    @{ f = "batch4_menagerie_roam.jpg"; r = 2; c = 2; cell = 66 } # glider_pilot

    # Batch 5: Leveling & Questing
    @{ f = "batch5_level_quest.jpg"; r = 0; c = 0; cell = 27 } # ding_10
    @{ f = "batch5_level_quest.jpg"; r = 0; c = 1; cell = 28 } # ding_20
    @{ f = "batch5_level_quest.jpg"; r = 0; c = 2; cell = 29 } # ding_30
    @{ f = "batch5_level_quest.jpg"; r = 1; c = 0; cell = 30 } # ding_40
    @{ f = "batch5_level_quest.jpg"; r = 1; c = 1; cell = 31 } # ding_50
    @{ f = "batch5_level_quest.jpg"; r = 1; c = 2; cell = 21 } # azeroths_finest
    @{ f = "batch5_level_quest.jpg"; r = 2; c = 0; cell = 32 } # quest_novice
    @{ f = "batch5_level_quest.jpg"; r = 2; c = 1; cell = 33 } # quest_journeyman
    @{ f = "batch5_level_quest.jpg"; r = 2; c = 2; cell = 34 } # quest_master

    # Batch 6: Dungeons, Combat & Fishing
    @{ f = "batch6_dungeon_fish.jpg"; r = 0; c = 0; cell = 35 } # dungeon_first
    @{ f = "batch6_dungeon_fish.jpg"; r = 0; c = 1; cell = 36 } # dungeon_veteran
    @{ f = "batch6_dungeon_fish.jpg"; r = 0; c = 2; cell = 16 } # boss_slayer
    @{ f = "batch6_dungeon_fish.jpg"; r = 1; c = 0; cell = 19 } # dungeon_master
    @{ f = "batch6_dungeon_fish.jpg"; r = 1; c = 1; cell = 15 } # jack_of_all_trades
    @{ f = "batch6_dungeon_fish.jpg"; r = 1; c = 2; cell = 18 } # master_of_arms
    @{ f = "batch6_dungeon_fish.jpg"; r = 2; c = 0; cell = 37 } # fish_novice
    @{ f = "batch6_dungeon_fish.jpg"; r = 2; c = 1; cell = 38 } # fish_journeyman
    @{ f = "batch6_dungeon_fish.jpg"; r = 2; c = 2; cell = 20 } # grand_angler

    # Batch 7: Professions, Gathering, Exploration & Cozy
    @{ f = "batch7_prof_cozy.jpg"; r = 0; c = 0; cell = 39 } # craft_novice
    @{ f = "batch7_prof_cozy.jpg"; r = 0; c = 1; cell = 40 } # craft_expert
    @{ f = "batch7_prof_cozy.jpg"; r = 0; c = 2; cell = 41 } # gather_novice
    @{ f = "batch7_prof_cozy.jpg"; r = 1; c = 0; cell = 42 } # gather_expert
    @{ f = "batch7_prof_cozy.jpg"; r = 1; c = 1; cell = 11 } # weather_watcher
    @{ f = "batch7_prof_cozy.jpg"; r = 1; c = 2; cell = 67 } # under_the_sea
    @{ f = "batch7_prof_cozy.jpg"; r = 2; c = 0; cell = 12 } # night_owl
    @{ f = "batch7_prof_cozy.jpg"; r = 2; c = 1; cell = 13 } # toasty_hatch
    @{ f = "batch7_prof_cozy.jpg"; r = 2; c = 2; cell = 14 } # tavern_regular

    # Batch 8: Cozy, Hidden & Prestige
    @{ f = "batch8_cozy_prestige.jpg"; r = 0; c = 0; cell = 23 } # midnight_snack
    @{ f = "batch8_cozy_prestige.jpg"; r = 0; c = 1; cell = 58 } # campfire_storyteller
    @{ f = "batch8_cozy_prestige.jpg"; r = 0; c = 2; cell = 65 } # sleepyhead
    @{ f = "batch8_cozy_prestige.jpg"; r = 1; c = 0; cell = 68 } # mail_call
    @{ f = "batch8_cozy_prestige.jpg"; r = 1; c = 1; cell = 69 } # window_shopper
    @{ f = "batch8_cozy_prestige.jpg"; r = 1; c = 2; cell = 72 } # over_9000
    @{ f = "batch8_cozy_prestige.jpg"; r = 2; c = 0; cell = 25 } # the_insane
    @{ f = "batch8_cozy_prestige.jpg"; r = 2; c = 1; cell = 10 } # dance_partner
    @{ f = "batch8_cozy_prestige.jpg"; r = 2; c = 2; cell = 61 } # social_butterfly

    # Batch 9: Social & Bouncy
    @{ f = "batch9_social_bouncy.jpg"; r = 0; c = 0; cell = 63 } # bouncy_companion
    @{ f = "batch9_social_bouncy.jpg"; r = 0; c = 1; cell = 64 } # bouncy_castle
    @{ f = "batch9_social_bouncy.jpg"; r = 0; c = 2; cell = 73 } # first_playdate
    @{ f = "batch9_social_bouncy.jpg"; r = 1; c = 0; cell = 74 } # long_distance_boop
    @{ f = "batch9_social_bouncy.jpg"; r = 1; c = 1; cell = 75 } # snack_courier
    @{ f = "batch9_social_bouncy.jpg"; r = 1; c = 2; cell = 76 } # campfire_circle
    @{ f = "batch9_social_bouncy.jpg"; r = 2; c = 0; cell = 77 } # odd_couple
)

$COLS = 16
$ROWS = 8
$CELL = 64
$atlas = [System.Drawing.Bitmap]::new($COLS * $CELL, $ROWS * $CELL, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$ag = [System.Drawing.Graphics]::FromImage($atlas)
$ag.Clear([System.Drawing.Color]::Transparent)
$ag.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy

$loaded = @{}
$extractedByCell = @{}

foreach ($m in $mapping) {
    $file = $m.f
    if (-not $loaded.ContainsKey($file)) {
        $loaded[$file] = [System.Drawing.Bitmap]::new((Join-Path $artDir $file))
    }
    $src = $loaded[$file]
    $cw = [int]($src.Width / 3)
    $ch = [int]($src.Height / 3)
    $icon = [MilestoneAtlasBuilder]::ExtractIcon($src, ($m.c * $cw), ($m.r * $ch), $cw, $ch, $CELL)
    $dc = $m.cell % $COLS
    $dr = [int][Math]::Floor($m.cell / $COLS)
    $ag.DrawImage($icon, ($dc * $CELL), ($dr * $CELL), $CELL, $CELL)
    $extractedByCell[$m.cell] = $icon
}

$ag.Dispose()
foreach ($bmp in $loaded.Values) { $bmp.Dispose() }

[MilestoneAtlasBuilder]::WriteTGA($atlas, $texPath)
Write-Output "Wrote $texPath ($($atlas.Width)x$($atlas.Height), $($mapping.Count) unique 64x64 icons)"
$atlas.Dispose()

# Render crisp 10x8 gallery contact sheet on Azerotchi dark bronze sockets
$gCols = 10
$gRows = [int][Math]::Ceiling($mapping.Count / $gCols)
$slot = 72
$margin = 16
$sheetW = ($margin * 2) + ($gCols * $slot) - 8
$sheetH = ($margin * 2) + ($gRows * $slot) - 8
$sheet = [System.Drawing.Bitmap]::new($sheetW, $sheetH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$sg = [System.Drawing.Graphics]::FromImage($sheet)
$sg.Clear([System.Drawing.Color]::FromArgb(255, 20, 17, 15))
$borderPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(255, 118, 92, 54), 2)
$socketBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 14, 11, 9))

for ($i = 0; $i -lt $mapping.Count; $i++) {
    $gc = $i % $gCols
    $gr = [int][Math]::Floor($i / $gCols)
    $x = $margin + ($gc * $slot)
    $y = $margin + ($gr * $slot)
    $sg.FillRectangle($socketBrush, $x, $y, 64, 64)
    $sg.DrawRectangle($borderPen, $x, $y, 64, 64)
    $ic = $extractedByCell[$i]
    if ($ic) {
        $sg.DrawImage($ic, $x, $y, 64, 64)
        $ic.Dispose()
    }
}

$sg.Dispose()
$sheet.Save($galleryPath, [System.Drawing.Imaging.ImageFormat]::Png)
$sheet.Dispose()
Write-Output "Wrote $galleryPath ($($sheetW)x$($sheetH))"
