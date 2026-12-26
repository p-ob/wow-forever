#!/usr/bin/env node
/**
 * Procedural 2D pixel-art asset generator for Azerotchi.
 * Generates power-of-two 32-bit uncompressed BGRA .tga textures in
 * addons/Azerotchi/src/Textures/ (bottom-left origin, matching WoW's TGA convention).
 *
 * Usage:
 *   node addons/Azerotchi/art/generate_assets.mjs
 *   node addons/Azerotchi/art/generate_assets.mjs --preview <outDir>
 */

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const TEX_DIR = path.resolve(__dirname, "..", "src", "Textures");
fs.mkdirSync(TEX_DIR, { recursive: true });

// ---------------------------------------------------------------------------
// Pixel Canvas & Encoders (TGA + PNG for preview contact sheets)
// ---------------------------------------------------------------------------

class Canvas {
  constructor(width, height) {
    this.width = width;
    this.height = height;
    this.data = new Uint8Array(width * height * 4); // RGBA
  }

  set(x, y, r, g, b, a = 255) {
    const ix = Math.round(x);
    const iy = Math.round(y);
    if (ix < 0 || ix >= this.width || iy < 0 || iy >= this.height) return;
    const idx = (iy * this.width + ix) * 4;
    if (a === 255) {
      this.data[idx] = r;
      this.data[idx + 1] = g;
      this.data[idx + 2] = b;
      this.data[idx + 3] = 255;
    } else if (a > 0) {
      const sa = a / 255;
      const da = this.data[idx + 3] / 255;
      const outA = sa + da * (1 - sa);
      if (outA > 0) {
        this.data[idx] = Math.round((r * sa + this.data[idx] * da * (1 - sa)) / outA);
        this.data[idx + 1] = Math.round((g * sa + this.data[idx + 1] * da * (1 - sa)) / outA);
        this.data[idx + 2] = Math.round((b * sa + this.data[idx + 2] * da * (1 - sa)) / outA);
        this.data[idx + 3] = Math.round(outA * 255);
      }
    }
  }

  get(x, y) {
    if (x < 0 || x >= this.width || y < 0 || y >= this.height) return [0, 0, 0, 0];
    const idx = (y * this.width + x) * 4;
    return [this.data[idx], this.data[idx + 1], this.data[idx + 2], this.data[idx + 3]];
  }

  rect(x, y, w, h, color) {
    const [r, g, b, a = 255] = color;
    for (let dy = 0; dy < h; dy++) {
      for (let dx = 0; dx < w; dx++) {
        this.set(x + dx, y + dy, r, g, b, a);
      }
    }
  }

  ellipse(cx, cy, rx, ry, color) {
    const [r, g, b, a = 255] = color;
    const x0 = Math.floor(cx - rx - 1);
    const x1 = Math.ceil(cx + rx + 1);
    const y0 = Math.floor(cy - ry - 1);
    const y1 = Math.ceil(cy + ry + 1);
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        const nx = (x - cx) / rx;
        const ny = (y - cy) / ry;
        if (nx * nx + ny * ny <= 1.0) {
          this.set(x, y, r, g, b, a);
        }
      }
    }
  }

  line(x0, y0, x1, y1, color) {
    const [r, g, b, a = 255] = color;
    let dx = Math.abs(x1 - x0);
    let dy = Math.abs(y1 - y0);
    let sx = x0 < x1 ? 1 : -1;
    let sy = y0 < y1 ? 1 : -1;
    let err = dx - dy;
    let x = x0;
    let y = y0;
    while (true) {
      this.set(x, y, r, g, b, a);
      if (x === x1 && y === y1) break;
      const e2 = 2 * err;
      if (e2 > -dy) { err -= dy; x += sx; }
      if (e2 < dx) { err += dx; y += sy; }
    }
  }

  outline(outlineColor, x0 = 0, y0 = 0, w = this.width, h = this.height) {
    const [or, og, ob, oa = 255] = outlineColor;
    const toPaint = [];
    for (let y = y0; y < y0 + h; y++) {
      for (let x = x0; x < x0 + w; x++) {
        if (this.get(x, y)[3] === 0) {
          const n =
            (x > x0 && this.get(x - 1, y)[3] > 180) ||
            (x < x0 + w - 1 && this.get(x + 1, y)[3] > 180) ||
            (y > y0 && this.get(x, y - 1)[3] > 180) ||
            (y < y0 + h - 1 && this.get(x, y + 1)[3] > 180);
          if (n) toPaint.push([x, y]);
        }
      }
    }
    for (const [x, y] of toPaint) {
      this.set(x, y, or, og, ob, oa);
    }
  }

  blit(src, dx, dy) {
    for (let y = 0; y < src.height; y++) {
      for (let x = 0; x < src.width; x++) {
        const [r, g, b, a] = src.get(x, y);
        if (a > 0) this.set(dx + x, dy + y, r, g, b, a);
      }
    }
  }

  scaleNearest(factor) {
    const out = new Canvas(this.width * factor, this.height * factor);
    for (let y = 0; y < this.height; y++) {
      for (let x = 0; x < this.width; x++) {
        const c = this.get(x, y);
        if (c[3] > 0) {
          out.rect(x * factor, y * factor, factor, factor, c);
        }
      }
    }
    return out;
  }

  writeTGA(filePath) {
    const header = Buffer.alloc(18, 0);
    header[2] = 2; // uncompressed true-color
    header.writeUInt16LE(this.width, 12);
    header.writeUInt16LE(this.height, 14);
    header[16] = 32; // 32-bit BGRA
    header[17] = 0x08; // 8 alpha bits, bottom-left origin

    const pixels = Buffer.alloc(this.width * this.height * 4);
    let p = 0;
    for (let y = this.height - 1; y >= 0; y--) {
      for (let x = 0; x < this.width; x++) {
        const idx = (y * this.width + x) * 4;
        pixels[p++] = this.data[idx + 2]; // B
        pixels[p++] = this.data[idx + 1]; // G
        pixels[p++] = this.data[idx];     // R
        pixels[p++] = this.data[idx + 3]; // A
      }
    }
    fs.writeFileSync(filePath, Buffer.concat([header, pixels]));
  }

  writePNG(filePath) {
    const crcTable = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
      let c = n;
      for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
      crcTable[n] = c >>> 0;
    }
    const crc32 = (buf) => {
      let c = 0xffffffff;
      for (let i = 0; i < buf.length; i++) c = crcTable[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
      return (c ^ 0xffffffff) >>> 0;
    };
    const chunk = (type, data) => {
      const len = Buffer.alloc(4);
      len.writeUInt32BE(data.length, 0);
      const t = Buffer.from(type, "ascii");
      const crcBuf = Buffer.alloc(4);
      crcBuf.writeUInt32BE(crc32(Buffer.concat([t, data])), 0);
      return Buffer.concat([len, t, data, crcBuf]);
    };

    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(this.width, 0);
    ihdr.writeUInt32BE(this.height, 4);
    ihdr[8] = 8; // bit depth
    ihdr[9] = 6; // RGBA

    const raw = Buffer.alloc((this.width * 4 + 1) * this.height);
    for (let y = 0; y < this.height; y++) {
      const rowStart = y * (this.width * 4 + 1);
      raw[rowStart] = 0; // filter None
      for (let x = 0; x < this.width; x++) {
        const s = (y * this.width + x) * 4;
        const d = rowStart + 1 + x * 4;
        raw[d] = this.data[s];
        raw[d + 1] = this.data[s + 1];
        raw[d + 2] = this.data[s + 2];
        raw[d + 3] = this.data[s + 3];
      }
    }

    const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
    const idat = zlib.deflateSync(raw);
    fs.writeFileSync(
      filePath,
      Buffer.concat([sig, chunk("IHDR", ihdr), chunk("IDAT", idat), chunk("IEND", Buffer.alloc(0))])
    );
  }
}

function hex(str, a = 255) {
  const s = str.replace("#", "");
  return [parseInt(s.slice(0, 2), 16), parseInt(s.slice(2, 4), 16), parseInt(s.slice(4, 6), 16), a];
}

// ---------------------------------------------------------------------------
// 1. Round / Egg-Shaped Azerotchi Shell (256x256, alpha-masked)
// ---------------------------------------------------------------------------

function buildShell(pal) {
  const c = new Canvas(256, 256);
  const cx = 128;
  const cy = 138;
  const p = pal || {};

  // Crafted Azerothian heirloom palette (parameterized for unlockable Shell Finishes #321)
  const OUTLINE = hex(p.OUTLINE || "#140f0c");
  const IRON_DARK = hex(p.IRON_DARK || "#261f1b");
  const IRON_MID = hex(p.IRON_MID || "#3d332c");
  const BRONZE_DEEP = hex(p.BRONZE_DEEP || "#6b4919");
  const BRONZE_DARK = hex(p.BRONZE_DARK || "#8f6524");
  const BRONZE_MID = hex(p.BRONZE_MID || "#c7963b");
  const BRONZE_BRIGHT = hex(p.BRONZE_BRIGHT || "#f0cf7b");
  const LEATHER_DEEP = hex(p.LEATHER_DEEP || "#221a15");
  const LEATHER_MID = hex(p.LEATHER_MID || "#30251e");
  const LEATHER_LIGHT = hex(p.LEATHER_LIGHT || "#3f3127");
  const LEATHER_WARM = hex(p.LEATHER_WARM || "#4d3c2f");
  const GEM_DARK = hex(p.GEM_DARK || "#7a1c22");
  const GEM_MID = hex(p.GEM_MID || "#c93038");
  const GEM_BRIGHT = hex(p.GEM_BRIGHT || "#ff8878");
  const RUNE_AMBER = hex(p.RUNE_AMBER || "#f5c45e", 215);
  const RUNE_GLOW = hex(p.RUNE_GLOW || "#d98b2b", 130);
  const SCREEN_BORDER = hex(p.SCREEN_BORDER || "#18120e");
  const SCREEN_BEVEL = hex(p.SCREEN_BEVEL || "#5c4427");

  // Deterministic organic hammered/leather grain helper (no grid artifacts)
  const grain = (x, y) => {
    const s = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
    return Math.floor((s - Math.floor(s)) * 16);
  };

  // Forged antique bronze lantern ring at top
  for (let y = 6; y <= 34; y++) {
    for (let x = 110; x <= 146; x++) {
      const dx = (x - cx) / 16;
      const dy = (y - 20) / 13;
      const d = dx * dx + dy * dy;
      if (d <= 1.0 && d >= 0.38) {
        const isOuter = d >= 0.82 || d <= 0.48;
        c.set(x, y, ...(isOuter ? OUTLINE : (y < 17 ? BRONZE_BRIGHT : (y < 24 ? BRONZE_MID : BRONZE_DARK))));
      }
    }
  }

  // Egg-shaped heirloom casing (wider below center, riveted antique bronze rim & dark oiled leather body)
  for (let y = 32; y <= 248; y++) {
    const ny = (y - cy) / 106;
    if (Math.abs(ny) > 1.0) continue;
    const taper = 1.0 + ny * 0.14;
    const rx = 96 * taper;
    for (let x = 20; x <= 236; x++) {
      const nx = (x - cx) / rx;
      const d = nx * nx + ny * ny;
      if (d > 1.0) continue;

      if (d > 0.945) {
        c.set(x, y, ...OUTLINE);
      } else if (d > 0.845) {
        // Hammered antique bronze outer bevel
        const light = -nx * 0.55 - ny * 0.65;
        const g = grain(x >> 1, y >> 1);
        if (light > 0.28) {
          c.set(x, y, ...(g > 12 ? BRONZE_MID : BRONZE_BRIGHT));
        } else if (light > -0.18) {
          c.set(x, y, ...(g > 13 ? BRONZE_DARK : BRONZE_MID));
        } else if (light > -0.55) {
          c.set(x, y, ...BRONZE_DARK);
        } else {
          c.set(x, y, ...BRONZE_DEEP);
        }
      } else if (d > 0.812) {
        // Recessed wrought-iron groove separating bronze rim from leather face
        c.set(x, y, ...OUTLINE);
      } else if (d > 0.785) {
        // Inner etched gold filigree accent ring
        const light = -nx * 0.5 - ny * 0.5;
        c.set(x, y, ...(light > 0 ? BRONZE_DARK : IRON_MID));
      } else {
        // Warm oiled dark-leather / tavern wood-slate face with subtle grain
        const shade = -nx * 0.4 - ny * 0.55;
        const g = grain(x >> 1, y >> 1);
        if (shade > 0.36) {
          c.set(x, y, ...(g > 11 ? LEATHER_LIGHT : LEATHER_WARM));
        } else if (shade > 0.04) {
          c.set(x, y, ...(g > 12 ? LEATHER_MID : LEATHER_LIGHT));
        } else if (shade > -0.34) {
          c.set(x, y, ...(g > 12 ? LEATHER_DEEP : LEATHER_MID));
        } else {
          c.set(x, y, ...LEATHER_DEEP);
        }
      }
    }
  }

  // Forged collar mount with inset crimson hearth gem (drawn after casing so top rim never overwrites the gem)
  c.rect(114, 27, 28, 12, OUTLINE);
  c.rect(116, 28, 24, 10, BRONZE_DARK);
  c.rect(118, 29, 20, 7, BRONZE_MID);
  c.rect(120, 30, 16, 2, BRONZE_BRIGHT);
  c.rect(124, 30, 8, 6, OUTLINE);
  c.rect(125, 31, 6, 4, GEM_DARK);
  c.rect(126, 31, 4, 3, GEM_MID);
  c.rect(126, 31, 2, 1, GEM_BRIGHT);

  // 4 forged brass rivets set into the diagonal bronze rim quadrants
  const rivets = [
    [66, 72], [190, 72],
    [47, 186], [209, 186],
  ];
  for (const [rx, ry] of rivets) {
    c.ellipse(rx, ry, 4, 4, OUTLINE);
    c.ellipse(rx, ry, 3, 3, BRONZE_DARK);
    c.ellipse(rx - 1, ry - 1, 1, 1, BRONZE_BRIGHT);
  }

  // Subtle carved dwarven/hearth amber rune pips on left & right flanks
  const runeSpots = [
    [46, 124], [43, 134], [46, 144],
    [210, 124], [213, 134], [210, 144],
  ];
  for (const [rx, ry] of runeSpots) {
    c.rect(rx - 2, ry - 2, 5, 5, RUNE_GLOW);
    c.rect(rx - 1, ry - 1, 3, 3, RUNE_AMBER);
  }

  // Carved dark-iron & riveted brass viewport frame (x: 66..190, y: 78..176)
  const sx0 = 66, sy0 = 78, sw = 124, sh = 98;
  for (let y = sy0 - 6; y < sy0 + sh + 6; y++) {
    for (let x = sx0 - 6; x < sx0 + sw + 6; x++) {
      const dx = Math.max(0, sx0 - x, x - (sx0 + sw - 1));
      const dy = Math.max(0, sy0 - y, y - (sy0 + sh - 1));
      const dist = Math.sqrt(dx * dx + dy * dy);
      if (dist <= 6) {
        if (dist >= 4.5) c.set(x, y, ...OUTLINE);
        else if (dist >= 2.6) c.set(x, y, ...(y < sy0 + 2 ? BRONZE_MID : (y > sy0 + sh - 2 ? BRONZE_DEEP : BRONZE_DARK)));
        else if (dist >= 1.2) c.set(x, y, ...SCREEN_BEVEL);
        else c.set(x, y, ...SCREEN_BORDER);
      }
    }
  }
  // Brass corner clasps on the scrying viewport
  const clasps = [
    [sx0 - 4, sy0 - 4],
    [sx0 + sw - 2, sy0 - 4],
    [sx0 - 4, sy0 + sh - 2],
    [sx0 + sw - 2, sy0 + sh - 2],
  ];
  for (const [kx, ky] of clasps) {
    c.rect(kx, ky, 6, 6, OUTLINE);
    c.rect(kx + 1, ky + 1, 4, 4, BRONZE_MID);
    c.rect(kx + 1, ky + 1, 2, 2, BRONZE_BRIGHT);
  }
  // Clear inner screen window to translucent dark backing so backdrop renders cleanly
  c.rect(sx0 + 2, sy0 + 2, sw - 4, sh - 4, [16, 14, 14, 238]);

  // 3 sunken wrought-iron & bronze sockets with finish-matched beveled enamel buttons
  const BTN_DEEP = hex(p.BTN_DEEP || "#520e12");
  const BTN_DARK = hex(p.BTN_DARK || "#7a171c");
  const BTN_MID = hex(p.BTN_MID || "#a32227");
  const BTN_BRIGHT = hex(p.BTN_BRIGHT || "#cc4347");
  const btnCenters = [[88, 206], [128, 214], [168, 206]];
  for (const [bx, by] of btnCenters) {
    c.ellipse(bx, by, 15, 15, OUTLINE);
    c.ellipse(bx, by, 14, 14, BRONZE_DARK);
    c.ellipse(bx, by - 1, 13, 13, BRONZE_MID);
    c.ellipse(bx, by, 11, 11, OUTLINE);
    c.ellipse(bx, by, 10, 10, BTN_DEEP);
    c.ellipse(bx, by - 1, 9, 9, BTN_DARK);
    c.ellipse(bx, by - 1, 8, 7, BTN_MID);
    c.ellipse(bx - 2, by - 4, 4, 2, BTN_BRIGHT);
  }

  return c;
}

// ---------------------------------------------------------------------------
// 2. Zone-Aware & Travel Pixel Backdrops (512x512 -> 4x4 grid of 128x128)
//    Row 0: forest (0,0), inn (1,0), sky (2,0), ocean (3,0)
//    Row 1: snow (0,1), dungeon (1,1), underwater (2,1), camp (3,1)
//    Row 2: desert (0,2), jungle (1,2), spooky (2,2), volcanic (3,2)
//    Row 3: coastal (0,3)  [cols 1..3 reserved for seasonal/holiday backdrops]
// ---------------------------------------------------------------------------

function buildBackdrops() {
  const c = new Canvas(512, 512);

  // --- (0,0) Forest (Elwynn / Teldrassil) ---
  {
    const ox = 0, oy = 0;
    for (let y = 0; y < 128; y++) {
      const t = y / 128;
      const sky = y < 84
        ? [Math.round(92 + t * 55), Math.round(168 + t * 45), Math.round(230 - t * 20), 255]
        : [58, 122, 54, 255];
      c.rect(ox, oy + y, 128, 1, sky);
    }
    // Fluffy pixel clouds
    const drawCloud = (cx, cy) => {
      c.ellipse(cx, cy, 14, 6, hex("#eef7ff"));
      c.ellipse(cx - 8, cy + 2, 9, 5, hex("#d6ebff"));
      c.ellipse(cx + 9, cy + 2, 10, 5, hex("#ffffff"));
    };
    drawCloud(30, 22);
    drawCloud(92, 30);
    // Distant hills
    c.ellipse(32, 90, 52, 24, hex("#4c9652"));
    c.ellipse(104, 92, 56, 26, hex("#3d8246"));
    // Pine trees
    const drawPine = (tx, ty, h) => {
      c.rect(tx - 2, ty, 5, 10, hex("#5c3d22"));
      for (let i = 0; i < 3; i++) {
        const w = Math.round((h * 0.45) - i * 3);
        const top = ty - h + i * Math.round(h * 0.28);
        for (let r = 0; r < 14; r++) {
          const span = Math.max(1, Math.round((r / 14) * w));
          c.rect(tx - span, top + r, span * 2 + 1, 1, r < 6 ? hex("#2f6e3a") : hex("#23542d"));
        }
      }
    };
    drawPine(20, 82, 34);
    drawPine(108, 84, 38);
    drawPine(94, 80, 26);
    // Foreground meadow & wildflowers
    c.rect(ox, oy + 86, 128, 42, hex("#59a848"));
    c.rect(ox, oy + 86, 128, 4, hex("#75c458"));
    c.rect(ox, oy + 112, 128, 16, hex("#448a38"));
    const flowers = [[18, 98, "#ffe26a"], [44, 106, "#ff87a2"], [86, 100, "#fff29c"], [112, 108, "#8ce0ff"]];
    for (const [fx, fy, col] of flowers) {
      c.rect(ox + fx, oy + fy, 3, 3, hex(col));
    }
  }

  // --- (1,0) Inn / Tavern (Resting) ---
  {
    const ox = 128, oy = 0;
    // Warm timber wall
    c.rect(ox, oy, 128, 90, hex("#593a24"));
    for (let y = 0; y < 90; y += 12) {
      c.rect(ox, oy + y, 128, 2, hex("#422918"));
    }
    // Vertical beams
    c.rect(ox + 6, oy, 8, 90, hex("#3a2213"));
    c.rect(ox + 114, oy, 8, 90, hex("#3a2213"));
    // Stone hearth fireplace in center-left
    c.rect(ox + 28, oy + 38, 44, 52, hex("#69625d"));
    c.rect(ox + 32, oy + 42, 36, 48, hex("#524c48"));
    c.rect(ox + 36, oy + 56, 28, 34, hex("#1d1412"));
    // Charred hearth logs & glowing ember bed (live animated flame rendered by SkyRenderer)
    c.rect(ox + 40, oy + 85, 20, 4, hex("#3b2316"));
    c.rect(ox + 43, oy + 83, 14, 3, hex("#59331d"));
    c.ellipse(ox + 50, oy + 86, 9, 3, hex("#c93c14"));
    c.ellipse(ox + 50, oy + 86, 5, 2, hex("#ff8826"));
    // Warm hearth glow aura
    c.ellipse(ox + 50, oy + 80, 26, 20, [255, 160, 60, 40]);
    // Hanging lantern on right
    c.rect(ox + 96, oy + 12, 2, 14, hex("#2b211a"));
    c.rect(ox + 91, oy + 26, 12, 14, hex("#3a2b1d"));
    c.rect(ox + 93, oy + 28, 8, 10, hex("#ffd666"));
    c.ellipse(ox + 97, oy + 33, 16, 14, [255, 210, 90, 45]);
    // Wooden floor
    c.rect(ox, oy + 90, 128, 38, hex("#7d5232"));
    c.rect(ox, oy + 90, 128, 3, hex("#9c6b43"));
    for (let x = 0; x < 128; x += 24) {
      c.rect(ox + x, oy + 93, 2, 35, hex("#5e3b22"));
    }
  }

  // --- (0,1) Snow (Dun Morogh / Winterspring) ---
  {
    const ox = 0, oy = 128;
    for (let y = 0; y < 90; y++) {
      const t = y / 90;
      c.rect(ox, oy + y, 128, 1, [Math.round(38 + t * 50), Math.round(68 + t * 65), Math.round(125 + t * 55), 255]);
    }
    // Snowy mountain peaks
    for (let r = 0; r < 46; r++) {
      c.rect(ox + 34 - r, oy + 38 + r, r * 2 + 1, 1, r < 16 ? hex("#eef7ff") : hex("#738fb5"));
      c.rect(ox + 92 - r, oy + 44 + r, r * 2 + 1, 1, r < 14 ? hex("#e3f2ff") : hex("#5d78a1"));
    }
    // Snowdrifts ground
    c.rect(ox, oy + 86, 128, 42, hex("#d9ecff"));
    c.ellipse(ox + 32, oy + 92, 46, 12, hex("#f2f9ff"));
    c.ellipse(ox + 98, oy + 96, 50, 14, hex("#ffffff"));
    // Falling pixel snowflakes
    const flakes = [[14, 18], [46, 12], [72, 26], [110, 16], [26, 48], [82, 54], [118, 44]];
    for (const [fx, fy] of flakes) {
      c.rect(ox + fx, oy + fy, 2, 2, hex("#ffffff"));
    }
  }

  // --- (1,1) Dungeon (Deadmines / Shadowfang) ---
  {
    const ox = 128, oy = 128;
    c.rect(ox, oy, 128, 128, hex("#272b38"));
    // Stone bricks
    for (let row = 0; row < 8; row++) {
      const by = oy + row * 12;
      c.rect(ox, by, 128, 1, hex("#191c26"));
      const shift = (row % 2) * 12;
      for (let col = 0; col < 6; col++) {
        c.rect(ox + shift + col * 24, by, 1, 12, hex("#191c26"));
      }
    }
    // Dungeon archway
    c.ellipse(ox + 64, oy + 62, 26, 32, hex("#141720"));
    c.rect(ox + 38, oy + 62, 52, 30, hex("#141720"));
    // Wall torches
    const drawTorch = (tx, ty) => {
      c.rect(ox + tx, oy + ty + 6, 4, 10, hex("#593a24"));
      c.ellipse(ox + tx + 2, oy + ty + 4, 4, 5, hex("#ff7722"));
      c.ellipse(ox + tx + 2, oy + ty + 4, 2, 3, hex("#ffe26a"));
      c.ellipse(ox + tx + 2, oy + ty + 4, 14, 14, [255, 140, 40, 45]);
    };
    drawTorch(18, 42);
    drawTorch(104, 42);
    // Mossy stone floor
    c.rect(ox, oy + 90, 128, 38, hex("#394052"));
    c.rect(ox, oy + 90, 128, 3, hex("#4c556b"));
    c.rect(ox + 16, oy + 98, 14, 4, hex("#3c6e47"));
    c.rect(ox + 92, oy + 106, 18, 4, hex("#3c6e47"));
  }

  // --- (2,0) Sky / Flight Path (High above Azeroth clouds & rushing wind) ---
  {
    const ox = 256, oy = 0;
    for (let y = 0; y < 128; y++) {
      const t = y / 128;
      c.rect(ox, oy + y, 128, 1, [
        Math.round(52 + t * 92),
        Math.round(138 + t * 82),
        Math.round(235 + t * 18),
        255,
      ]);
    }
    // Distant tiny mountaintops far below
    for (let r = 0; r < 26; r++) {
      c.rect(ox + 26 - r, oy + 102 + r, r * 2 + 1, 1, r < 8 ? hex("#d9f0ff") : hex("#6c9bc7"));
      c.rect(ox + 98 - r, oy + 106 + r, r * 2 + 1, 1, r < 7 ? hex("#d9f0ff") : hex("#5c8bb8"));
    }
    // Fluffy layered clouds
    const cloud = (cx, cy, rx, ry) => {
      c.ellipse(ox + cx, oy + cy, rx, ry, hex("#f2faff"));
      c.ellipse(ox + cx - Math.round(rx * 0.55), oy + cy + 2, Math.round(rx * 0.65), Math.round(ry * 0.75), hex("#d6eeff"));
      c.ellipse(ox + cx + Math.round(rx * 0.55), oy + cy + 2, Math.round(rx * 0.6), Math.round(ry * 0.75), hex("#ffffff"));
    };
    cloud(28, 28, 18, 7);
    cloud(98, 42, 20, 8);
    cloud(56, 98, 28, 9);
    cloud(112, 108, 22, 8);
    // Crisp horizontal wind-speed streaks
    c.rect(ox + 8, oy + 52, 34, 2, [255, 255, 255, 190]);
    c.rect(ox + 72, oy + 66, 44, 2, [255, 255, 255, 200]);
    c.rect(ox + 16, oy + 78, 26, 2, [215, 244, 255, 180]);
    c.rect(ox + 54, oy + 20, 28, 1, [255, 255, 255, 170]);
  }

  // --- (3,0) Ocean (Open sparkling sea sky & layered waves for boat voyages) ---
  {
    const ox = 384, oy = 0;
    // Bright sea sky
    for (let y = 0; y < 58; y++) {
      const t = y / 58;
      c.rect(ox, oy + y, 128, 1, [
        Math.round(88 + t * 80),
        Math.round(176 + t * 50),
        Math.round(240 + t * 10),
        255,
      ]);
    }
    // Warm sun & fluffy cloud
    c.ellipse(ox + 102, oy + 22, 10, 10, hex("#fff2a6"));
    c.ellipse(ox + 102, oy + 22, 16, 16, [255, 238, 140, 55]);
    c.ellipse(ox + 34, oy + 24, 16, 6, hex("#ffffff"));
    // Deep sparkling sea all the way to the bottom
    for (let y = 58; y < 128; y++) {
      const t = (y - 58) / 70;
      c.rect(ox, oy + y, 128, 1, [
        Math.round(22 + t * 18),
        Math.round(102 + t * 44),
        Math.round(174 + t * 30),
        255,
      ]);
    }
    // Layered whitecap wave crests
    for (let wx = 6; wx < 120; wx += 26) {
      c.rect(ox + wx, oy + 68, 12, 2, hex("#b8e8ff"));
      c.rect(ox + wx + 10, oy + 84, 14, 2, hex("#d6f4ff"));
      c.rect(ox + wx + 4, oy + 104, 16, 2, hex("#9be0ff"));
      c.rect(ox + wx + 12, oy + 118, 12, 2, hex("#c2eeff"));
    }
  }

  // --- (2,1) Underwater (Sunbeams, swaying kelp & sandy seafloor) ---
  {
    const ox = 256, oy = 128;
    // Deep ocean gradient
    for (let y = 0; y < 104; y++) {
      const t = y / 104;
      c.rect(ox, oy + y, 128, 1, [
        Math.round(32 - t * 18),
        Math.round(156 - t * 68),
        Math.round(196 - t * 56),
        255,
      ]);
    }
    // Shimmering wavy water surface at top
    c.rect(ox, oy, 128, 8, hex("#7be6ff"));
    for (let wx = 0; wx < 128; wx += 16) {
      c.ellipse(ox + wx + 8, oy + 8, 9, 3, hex("#59d4f5"));
    }
    // Diagonal sunbeams streaming down
    for (let y = 8; y < 100; y++) {
      const shift = Math.round((y - 8) * 0.25);
      c.rect(ox + 22 + shift, oy + y, 10, 1, [160, 245, 255, 36]);
      c.rect(ox + 66 + shift, oy + y, 14, 1, [160, 245, 255, 32]);
    }
    // Sandy seafloor
    c.rect(ox, oy + 100, 128, 28, hex("#c9b079"));
    c.rect(ox, oy + 100, 128, 3, hex("#e3cc96"));
    c.ellipse(ox + 30, oy + 114, 8, 3, hex("#a88e59"));
    c.ellipse(ox + 92, oy + 112, 10, 3, hex("#b39962"));
    // Swaying green kelp fronds on left and right edges
    const drawKelp = (kx, h) => {
      for (let i = 0; i < h; i++) {
        const sway = Math.round(Math.sin(i * 0.28) * 3);
        c.rect(ox + kx + sway, oy + 104 - i, 4, 2, i % 6 < 3 ? hex("#288a5c") : hex("#3cb371"));
      }
    };
    drawKelp(12, 56);
    drawKelp(22, 38);
    drawKelp(106, 52);
    drawKelp(116, 36);
    // Tiny ambient background bubbles
    c.rect(ox + 18, oy + 32, 3, 3, [200, 250, 255, 160]);
    c.rect(ox + 104, oy + 26, 2, 2, [200, 250, 255, 160]);
    c.rect(ox + 88, oy + 52, 3, 3, [200, 250, 255, 140]);
  }

  // --- (3,1) Campfire Night (Starry twilight meadow + warm centered firelight pool) ---
  {
    const ox = 384, oy = 128;
    // Starry twilight indigo sky
    for (let y = 0; y < 84; y++) {
      const t = y / 84;
      c.rect(ox, oy + y, 128, 1, [
        Math.round(18 + t * 24),
        Math.round(22 + t * 26),
        Math.round(52 + t * 34),
        255,
      ]);
    }
    // Twinkling pixel stars & crescent moon
    const stars = [[14, 14], [38, 22], [62, 12], [88, 26], [112, 16], [24, 38], [76, 34]];
    for (const [sx, sy] of stars) {
      c.rect(ox + sx, oy + sy, 2, 2, hex("#fff5cc"));
    }
    c.ellipse(ox + 104, oy + 22, 7, 7, hex("#ffe999"));
    c.ellipse(ox + 107, oy + 20, 6, 6, hex("#1c2244"));
    // Silhouetted night pine trees
    const nightPine = (tx, ty, h) => {
      c.rect(ox + tx - 2, oy + ty, 4, 10, hex("#1c1a24"));
      for (let i = 0; i < 3; i++) {
        const w = Math.round(h * 0.42 - i * 3);
        const top = ty - h + i * Math.round(h * 0.28);
        for (let r = 0; r < 14; r++) {
          const span = Math.max(1, Math.round((r / 14) * w));
          c.rect(ox + tx - span, oy + top + r, span * 2 + 1, 1, hex("#162926"));
        }
      }
    };
    nightPine(16, 82, 36);
    nightPine(110, 84, 38);
    nightPine(94, 80, 26);
    // Night meadow ground
    c.rect(ox, oy + 84, 128, 44, hex("#213829"));
    c.rect(ox, oy + 84, 128, 3, hex("#2e4f38"));
    // Warm amber firelight glow centered on ground (where the animated campfire sits!)
    c.ellipse(ox + 68, oy + 96, 44, 24, [255, 130, 35, 55]);
    c.ellipse(ox + 68, oy + 98, 28, 14, [255, 175, 65, 85]);
    c.ellipse(ox + 68, oy + 100, 14, 7, [255, 220, 120, 110]);
  }

  const drawTile = (col, row, fn) => {
    const t = new Canvas(128, 128);
    fn(t);
    c.blit(t, col * 128, row * 128);
  };

  // --- (0,2) Savanna / Desert (The Barrens / Tanaris / Durotar) ---
  drawTile(0, 2, (t) => {
    for (let y = 0; y < 86; y++) {
      const k = y / 86;
      t.rect(0, y, 128, 1, [
        Math.round(238 + k * 14),
        Math.round(166 + k * 48),
        Math.round(88 + k * 44),
        255,
      ]);
    }
    t.ellipse(98, 24, 12, 12, hex("#fff4b8"));
    t.ellipse(98, 24, 18, 18, [255, 232, 130, 55]);
    t.rect(10, 58, 42, 28, hex("#b85d34"));
    t.rect(16, 52, 30, 8, hex("#cc6d3d"));
    t.rect(16, 52, 30, 2, hex("#e38b54"));
    t.rect(78, 66, 36, 20, hex("#a8522d"));
    t.rect(0, 84, 128, 44, hex("#d99e4c"));
    t.ellipse(34, 90, 54, 14, hex("#e8b460"));
    t.ellipse(98, 96, 56, 15, hex("#cf9240"));
    t.rect(0, 112, 128, 16, hex("#ba7d32"));
    t.rect(102, 68, 4, 22, hex("#6b4222"));
    t.ellipse(104, 64, 16, 5, hex("#598236"));
    t.ellipse(102, 62, 12, 3, hex("#75a346"));
    t.rect(22, 76, 4, 16, hex("#3d7d3a"));
    t.rect(18, 80, 4, 3, hex("#3d7d3a"));
    t.rect(18, 77, 2, 4, hex("#3d7d3a"));
    t.rect(26, 82, 4, 3, hex("#3d7d3a"));
    t.rect(28, 79, 2, 4, hex("#3d7d3a"));
  });

  // --- (1,2) Jungle / Tropics (Stranglethorn Vale / Un'Goro / Feralas) ---
  drawTile(1, 2, (t) => {
    for (let y = 0; y < 84; y++) {
      const k = y / 84;
      t.rect(0, y, 128, 1, [
        Math.round(54 + k * 44),
        Math.round(142 + k * 42),
        Math.round(124 + k * 28),
        255,
      ]);
    }
    t.ellipse(28, 68, 38, 22, hex("#1d5c34"));
    t.ellipse(92, 66, 44, 24, hex("#184f2c"));
    t.rect(16, 34, 20, 56, hex("#69736b"));
    t.rect(13, 30, 26, 6, hex("#7d877f"));
    t.rect(18, 44, 16, 3, hex("#4b544d"));
    t.rect(18, 58, 16, 3, hex("#4b544d"));
    t.rect(14, 32, 10, 6, hex("#3a8f46"));
    t.rect(24, 50, 12, 8, hex("#2d783a"));
    t.rect(0, 0, 128, 14, hex("#164726"));
    t.ellipse(26, 14, 26, 8, hex("#1f6134"));
    t.ellipse(94, 14, 32, 9, hex("#1f6134"));
    t.rect(52, 12, 2, 34, hex("#2d8040"));
    t.rect(84, 14, 2, 26, hex("#3ca152"));
    t.rect(112, 14, 2, 40, hex("#2d8040"));
    t.rect(0, 86, 128, 42, hex("#276e36"));
    t.rect(0, 86, 128, 4, hex("#46a352"));
    t.rect(0, 112, 128, 16, hex("#1b5227"));
    t.ellipse(106, 88, 16, 7, hex("#3ca152"));
    t.rect(98, 96, 4, 4, hex("#ff6b8b"));
    t.rect(38, 102, 4, 4, hex("#ffe45c"));
  });

  // --- (2,2) Spooky / Dusk & Swamp (Duskwood / Tirisfal / Plaguelands) ---
  drawTile(2, 2, (t) => {
    for (let y = 0; y < 86; y++) {
      const k = y / 86;
      t.rect(0, y, 128, 1, [
        Math.round(34 + k * 24),
        Math.round(28 + k * 26),
        Math.round(62 + k * 32),
        255,
      ]);
    }
    t.ellipse(94, 26, 14, 14, [190, 220, 210, 45]);
    t.ellipse(94, 26, 9, 9, hex("#d6ebd9"));
    t.ellipse(92, 24, 3, 3, hex("#b3ccb8"));
    const deadTree = (tx, ty) => {
      t.rect(tx, ty, 6, 36, hex("#1c1724"));
      t.line(tx + 2, ty + 10, tx - 10, ty - 4, hex("#1c1724"));
      t.line(tx + 4, ty + 8, tx + 14, ty - 6, hex("#1c1724"));
      t.line(tx + 3, ty + 18, tx - 8, ty + 10, hex("#1c1724"));
    };
    deadTree(18, 52);
    deadTree(104, 56);
    t.rect(0, 84, 128, 44, hex("#212b29"));
    t.ellipse(34, 88, 46, 10, hex("#2b3b36"));
    t.ellipse(96, 92, 48, 11, hex("#1b2422"));
    t.ellipse(36, 98, 34, 6, [120, 225, 165, 55]);
    t.ellipse(88, 104, 38, 7, [145, 130, 230, 50]);
    t.rect(42, 62, 2, 2, hex("#8cffaa"));
    t.rect(74, 54, 2, 2, hex("#b89eff"));
    t.rect(28, 74, 2, 2, hex("#8cffaa"));
  });

  // --- (3,2) Volcanic / Ash (Searing Gorge / Burning Steppes / Blackrock) ---
  drawTile(3, 2, (t) => {
    for (let y = 0; y < 86; y++) {
      const k = y / 86;
      t.rect(0, y, 128, 1, [
        Math.round(52 + k * 76),
        Math.round(22 + k * 32),
        Math.round(26 + k * 14),
        255,
      ]);
    }
    for (let r = 0; r < 48; r++) {
      t.rect(28 - Math.round(r * 0.7), 38 + r, Math.round(r * 1.4) + 1, 1, hex("#241c21"));
      t.rect(96 - Math.round(r * 0.8), 34 + r, Math.round(r * 1.6) + 1, 1, hex("#1c1519"));
    }
    t.ellipse(96, 36, 16, 6, [255, 105, 30, 75]);
    t.rect(0, 84, 128, 44, hex("#2b2326"));
    t.rect(0, 84, 128, 3, hex("#423538"));
    t.ellipse(64, 102, 42, 6, hex("#ff4d1a"));
    t.ellipse(64, 102, 32, 4, hex("#ff9e2b"));
    t.ellipse(64, 102, 18, 2, hex("#fff099"));
    const embers = [[20, 44], [48, 32], [72, 48], [108, 28], [60, 66], [88, 62]];
    for (const [ex, ey] of embers) {
      t.rect(ex, ey, 2, 2, hex("#ffae2b"));
    }
  });

  // --- (0,3) Coastal / Harbor (Westfall / Booty Bay / Darkshore) ---
  drawTile(0, 3, (t) => {
    for (let y = 0; y < 64; y++) {
      const k = y / 64;
      t.rect(0, y, 128, 1, [
        Math.round(82 + k * 88),
        Math.round(174 + k * 52),
        Math.round(238 + k * 14),
        255,
      ]);
    }
    t.ellipse(34, 20, 16, 6, hex("#ffffff"));
    t.rect(72, 24, 3, 1, hex("#ffffff"));
    t.rect(75, 25, 2, 1, hex("#ffffff"));
    t.rect(77, 24, 3, 1, hex("#ffffff"));
    t.rect(94, 46, 34, 32, hex("#b88e5a"));
    t.rect(98, 24, 10, 24, hex("#f5f5f5"));
    t.rect(98, 28, 10, 4, hex("#d93232"));
    t.rect(98, 38, 10, 4, hex("#d93232"));
    t.rect(97, 20, 12, 4, hex("#3c404a"));
    t.rect(100, 21, 6, 3, hex("#ffe45c"));
    t.rect(0, 64, 128, 28, hex("#2698c9"));
    t.rect(12, 70, 16, 2, hex("#9be8ff"));
    t.rect(54, 76, 20, 2, hex("#c2f2ff"));
    t.rect(26, 84, 14, 2, hex("#d6f8ff"));
    t.rect(0, 90, 128, 38, hex("#e8ca82"));
    t.rect(0, 90, 128, 3, hex("#fff2c2"));
    t.rect(0, 114, 128, 14, hex("#cfa863"));
    t.rect(6, 80, 4, 20, hex("#6b4423"));
    t.rect(24, 82, 4, 18, hex("#6b4423"));
    t.rect(4, 84, 26, 4, hex("#8f5d32"));
  });

  // --- (1,3) Spirit World / Graveyard (WoW Spirit Healer NPC + tombstones, outdoor day/night aware, #394) ---
  drawTile(1, 3, (t) => {
    // Pale misty Spirit World daylight sky (naturally shifts to twilight & starlit midnight via Environment)
    for (let y = 0; y < 74; y++) {
      const k = y / 74;
      t.rect(0, y, 128, 1, [
        Math.round(108 + k * 78),
        Math.round(136 + k * 72),
        Math.round(164 + k * 66),
        255,
      ]);
    }
    // Soft overcast spectral clouds
    t.ellipse(28, 18, 22, 6, [222, 236, 246, 150]);
    t.ellipse(76, 14, 26, 6, [215, 232, 244, 130]);
    t.ellipse(110, 24, 18, 5, [224, 238, 248, 140]);

    // Distant misty graveyard ridge
    t.ellipse(26, 76, 44, 16, hex("#5e7382"));
    t.ellipse(98, 74, 48, 18, hex("#526675"));

    // Gnarled dead graveyard tree on the far right (framing the graveyard without blocking the Spirit Healer)
    t.rect(111, 34, 5, 48, hex("#34404a"));
    t.rect(112, 36, 2, 44, hex("#465663"));
    t.line(113, 44, 123, 34, hex("#34404a"));
    t.line(111, 48, 102, 39, hex("#34404a"));
    t.line(113, 56, 122, 50, hex("#34404a"));
    t.line(111, 40, 105, 31, hex("#34404a"));

    // Wrought-iron graveyard fence along the ridge
    const FENCE = hex("#29343d");
    t.rect(0, 74, 128, 2, FENCE);
    t.rect(0, 81, 128, 2, FENCE);
    for (let fx = 4; fx < 126; fx += 8) {
      t.rect(fx, 68, 2, 16, FENCE);
      t.rect(fx, 66, 2, 2, hex("#435461"));
    }

    // Weathered stone WoW tombstones
    const drawHeadstone = (hx, hy, hw, hh, cross) => {
      t.rect(hx, hy + 2, hw, hh - 2, hex("#53636e"));
      t.rect(hx + 1, hy, hw - 2, 3, hex("#687b87"));
      t.rect(hx + 1, hy + 2, 2, hh - 3, hex("#8398a6"));
      t.rect(hx + hw - 2, hy + 2, 2, hh - 2, hex("#39454f"));
      if (cross) {
        const cx = hx + Math.floor(hw / 2);
        t.rect(cx, hy + 4, 1, 7, hex("#2c363e"));
        t.rect(cx - 2, hy + 6, 5, 1, hex("#2c363e"));
      } else {
        t.rect(hx + 3, hy + 5, hw - 6, 1, hex("#39454f"));
        t.rect(hx + 3, hy + 8, hw - 7, 1, hex("#39454f"));
      }
    };
    drawHeadstone(8, 69, 10, 16, false);
    drawHeadstone(76, 71, 9, 14, false);
    drawHeadstone(92, 67, 11, 18, true);

    // Hovering WoW Spirit Healer NPC on the left-center (x=34, y=44) so she stays completely clear
    // of the top-right reaction overlay while framing the Spirit companion!
    const shx = 34;
    const shy = 44;
    // Soft luminous ethereal aura + subtle dusk contrast halo so her wings read crisply in both day & night
    t.ellipse(shx, shy + 4, 21, 19, [88, 132, 164, 52]);
    t.ellipse(shx, shy + 2, 14, 14, [188, 238, 255, 68]);
    // Outstretched feathery angel wings (left & right)
    const WING_EDGE = [76, 142, 184, 225];
    const WING_OUT = [132, 208, 240, 225];
    const WING_MID = [196, 240, 255, 238];
    const WING_HI = [242, 253, 255, 248];
    // Left wing sweep
    t.ellipse(shx - 11, shy - 1, 10, 4.5, WING_EDGE);
    t.ellipse(shx - 11, shy - 2, 8.5, 3.5, WING_OUT);
    t.ellipse(shx - 10, shy - 3, 6.5, 2.5, WING_MID);
    t.rect(shx - 18, shy - 5, 8, 2, WING_HI);
    t.rect(shx - 16, shy + 1, 5, 2, WING_OUT);
    t.rect(shx - 12, shy + 3, 4, 2, WING_MID);
    // Right wing sweep
    t.ellipse(shx + 11, shy - 1, 10, 4.5, WING_EDGE);
    t.ellipse(shx + 11, shy - 2, 8.5, 3.5, WING_OUT);
    t.ellipse(shx + 10, shy - 3, 6.5, 2.5, WING_MID);
    t.rect(shx + 11, shy - 5, 8, 2, WING_HI);
    t.rect(shx + 12, shy + 1, 5, 2, WING_OUT);
    t.rect(shx + 9, shy + 3, 4, 2, WING_MID);
    // Flowing translucent spectral robes tapering into mist
    t.ellipse(shx, shy + 11, 6.5, 11, WING_EDGE);
    t.ellipse(shx, shy + 11, 5.5, 10, [132, 206, 240, 215]);
    t.rect(shx - 4, shy + 2, 8, 14, [182, 234, 252, 230]);
    t.rect(shx - 2, shy + 3, 4, 13, [230, 250, 255, 245]);
    // Outstretched welcoming arms
    t.rect(shx - 8, shy + 3, 4, 2, WING_HI);
    t.rect(shx + 5, shy + 3, 4, 2, WING_HI);
    // Hooded angelic head & radiant halo
    t.ellipse(shx, shy - 4, 4.5, 4.5, WING_EDGE);
    t.ellipse(shx, shy - 4, 3.5, 3.5, [196, 240, 255, 245]);
    t.ellipse(shx, shy - 4, 2, 2, [245, 254, 255, 255]);
    t.rect(shx - 3, shy - 11, 6, 1, [255, 255, 255, 248]);
    t.rect(shx - 4, shy - 10, 1, 1, [190, 240, 255, 230]);
    t.rect(shx + 3, shy - 10, 1, 1, [190, 240, 255, 230]);

    // Graveyard mossy ground & rolling misty earth
    t.rect(0, 84, 128, 44, hex("#34444d"));
    t.ellipse(32, 88, 46, 10, hex("#435761"));
    t.ellipse(96, 90, 48, 10, hex("#3c4f59"));
    // Ethereal swirling ground mist bands
    t.ellipse(30, 96, 36, 6, [184, 228, 245, 58]);
    t.ellipse(92, 102, 40, 6, [170, 222, 244, 52]);
    t.ellipse(58, 112, 46, 5, [196, 236, 252, 46]);
    // Tiny floating pale-cyan graveyard soul motes
    t.rect(36, 54, 2, 2, [215, 248, 255, 210]);
    t.rect(64, 46, 2, 2, [170, 232, 255, 195]);
    t.rect(114, 50, 2, 2, [215, 248, 255, 200]);
  });

  return c;
}

// ---------------------------------------------------------------------------
// 3. Expressive Pixel Overlay Icons (128x512 -> 4x16 grid of 32x32)
// ---------------------------------------------------------------------------

function buildOverlays() {
  const sheet = new Canvas(128, 512);
  const OUTLINE = hex("#1b1626");

  const cell = (idx, drawFn) => {
    const col = idx % 4;
    const row = Math.floor(idx / 4);
    const tile = new Canvas(32, 32);
    drawFn(tile);
    tile.outline(OUTLINE);
    sheet.blit(tile, col * 32, row * 32);
  };

  // 0: heart
  cell(0, (t) => {
    t.ellipse(11, 13, 6, 6, hex("#ff4d6d"));
    t.ellipse(21, 13, 6, 6, hex("#ff4d6d"));
    for (let y = 14; y <= 25; y++) {
      const span = Math.max(0, Math.round(11 - (y - 14) * 1.0));
      t.rect(16 - span, y, span * 2, 1, hex("#e63556"));
    }
    t.rect(9, 10, 3, 3, hex("#ffb3c1"));
  });

  // 1: snack (roast drumstick)
  cell(1, (t) => {
    t.ellipse(13, 15, 8, 6, hex("#c96d2c"));
    t.ellipse(12, 13, 6, 4, hex("#e68a3e"));
    t.rect(9, 11, 4, 2, hex("#ffd18a"));
    t.line(19, 18, 25, 22, hex("#f5ebd6"));
    t.line(19, 19, 25, 23, hex("#e3d4b8"));
    t.ellipse(26, 21, 2, 2, hex("#ffffff"));
    t.ellipse(25, 24, 2, 2, hex("#ffffff"));
  });

  // 2: drink (sapphire mana/water flask)
  cell(2, (t) => {
    t.rect(13, 6, 6, 3, hex("#b87c3e")); // cork
    t.rect(12, 9, 8, 4, hex("#c9e4ff")); // neck
    t.ellipse(16, 20, 8, 8, hex("#4aa3ff"));
    t.ellipse(16, 21, 6, 6, hex("#2274e6"));
    t.rect(11, 16, 3, 4, hex("#a8dcff"));
    t.rect(22, 8, 2, 2, hex("#9be3ff"));
    t.rect(25, 12, 2, 2, hex("#d6f5ff"));
  });

  // 3: zzz
  cell(3, (t) => {
    const drawZ = (x, y, s, col) => {
      t.rect(x, y, s, 2, col);
      t.line(x + s - 1, y + 1, x, y + s - 2, col);
      t.line(x + s - 2, y + 1, x + 1, y + s - 2, col);
      t.rect(x, y + s - 2, s, 2, col);
    };
    drawZ(7, 17, 7, hex("#a99cff"));
    drawZ(15, 11, 6, hex("#c8bfff"));
    drawZ(22, 6, 5, hex("#e6e0ff"));
  });

  // 4: grumpy storm cloud + lightning
  cell(4, (t) => {
    t.ellipse(11, 13, 6, 5, hex("#596075"));
    t.ellipse(18, 11, 7, 6, hex("#6c748c"));
    t.ellipse(22, 14, 5, 4, hex("#4c5266"));
    t.rect(9, 14, 15, 4, hex("#4c5266"));
    t.line(16, 18, 13, 22, hex("#ffe24a"));
    t.line(13, 22, 18, 22, hex("#ffe24a"));
    t.line(18, 22, 14, 27, hex("#ffae2b"));
  });

  // 5: scared (sweat drop + exclamation)
  cell(5, (t) => {
    t.ellipse(11, 19, 4, 5, hex("#66d4ff"));
    t.rect(10, 12, 2, 4, hex("#66d4ff"));
    t.rect(9, 17, 2, 3, hex("#d6f6ff"));
    t.rect(20, 8, 4, 11, hex("#ff5964"));
    t.rect(20, 22, 4, 4, hex("#ff5964"));
  });

  // 6: music notes
  cell(6, (t) => {
    t.rect(12, 8, 11, 3, hex("#ffd64a"));
    t.rect(12, 10, 2, 12, hex("#ffd64a"));
    t.rect(21, 10, 2, 10, hex("#ffd64a"));
    t.ellipse(10, 22, 4, 3, hex("#66e3ff"));
    t.ellipse(19, 20, 4, 3, hex("#66e3ff"));
  });

  // 7: quest golden !
  cell(7, (t) => {
    t.rect(13, 6, 6, 13, hex("#ffd233"));
    t.rect(14, 7, 2, 10, hex("#fff2a6"));
    t.rect(13, 22, 6, 5, hex("#ffd233"));
    t.rect(6, 10, 3, 3, hex("#fff5b8"));
    t.rect(23, 14, 3, 3, hex("#fff5b8"));
  });

  // 8: star (level up / evolve)
  cell(8, (t) => {
    t.ellipse(16, 16, 5, 5, hex("#ffe45c"));
    t.rect(14, 5, 4, 22, hex("#ffd233"));
    t.rect(5, 14, 22, 4, hex("#ffd233"));
    t.rect(15, 8, 2, 16, hex("#ffffff"));
    t.rect(8, 15, 16, 2, hex("#ffffff"));
  });

  // 9: confetti + mini crown (dungeon clear!)
  cell(9, (t) => {
    // Mini gold crown
    t.rect(8, 17, 16, 7, hex("#f5b82e"));
    t.rect(8, 11, 3, 6, hex("#ffd84d"));
    t.rect(14, 9, 4, 8, hex("#ffd84d"));
    t.rect(21, 11, 3, 6, hex("#ffd84d"));
    t.rect(15, 19, 2, 2, hex("#ff4d6d"));
    // Confetti bits
    t.rect(5, 6, 3, 3, hex("#59d4ff"));
    t.rect(24, 6, 3, 3, hex("#ff6699"));
    t.rect(25, 15, 2, 2, hex("#7dff7d"));
    t.rect(5, 15, 2, 2, hex("#ffe45c"));
  });

  // 10: tiny battle helm (boss pull / kill)
  cell(10, (t) => {
    t.ellipse(16, 16, 9, 8, hex("#8f9bb3"));
    t.ellipse(15, 14, 7, 5, hex("#bac6db"));
    t.rect(14, 8, 4, 15, hex("#e8b83a"));
    t.rect(9, 17, 14, 3, hex("#242936"));
    t.rect(6, 10, 3, 4, hex("#fff2cc"));
    t.rect(23, 10, 3, 4, hex("#fff2cc"));
  });

  // 11: wave / sparkle burst (/wave, /thanks)
  cell(11, (t) => {
    t.ellipse(16, 17, 6, 6, hex("#ffcf9e"));
    t.rect(11, 8, 3, 8, hex("#ffcf9e"));
    t.rect(15, 7, 3, 9, hex("#ffcf9e"));
    t.rect(19, 9, 3, 7, hex("#ffcf9e"));
    t.rect(6, 7, 3, 2, hex("#7be3f6"));
    t.rect(24, 9, 3, 2, hex("#7be3f6"));
  });

  // 12: fish (fishing / swimming)
  cell(12, (t) => {
    t.ellipse(14, 16, 8, 5, hex("#4aa3ff"));
    t.ellipse(13, 15, 6, 3, hex("#8cd3ff"));
    t.rect(21, 13, 5, 6, hex("#2c78d4"));
    t.rect(9, 15, 2, 2, hex("#1b1626"));
    t.rect(6, 8, 2, 2, hex("#b8f0ff"));
    t.rect(24, 8, 2, 2, hex("#b8f0ff"));
  });

  // 13: sparkle
  cell(13, (t) => {
    const spark = (x, y, r, col) => {
      t.rect(x - r, y, r * 2 + 1, 1, col);
      t.rect(x, y - r, 1, r * 2 + 1, col);
      t.rect(x, y, 1, 1, hex("#ffffff"));
    };
    spark(12, 12, 5, hex("#ffe45c"));
    spark(22, 19, 4, hex("#7be3f6"));
    spark(10, 23, 3, hex("#ffb3d9"));
  });

  // 14: badge_egg
  cell(14, (t) => {
    t.ellipse(16, 17, 8, 10, hex("#f7ebd2"));
    t.ellipse(14, 14, 4, 5, hex("#ffffff"));
    t.rect(12, 19, 3, 3, hex("#d99a36"));
    t.rect(18, 14, 3, 3, hex("#d99a36"));
  });

  // 15: lock_open (Uncontained "Let Out" icon)
  cell(15, (t) => {
    t.rect(9, 15, 14, 11, hex("#e8b83a"));
    t.rect(11, 17, 10, 7, hex("#ffd866"));
    t.rect(15, 19, 2, 4, hex("#593a14"));
    t.rect(11, 7, 2, 8, hex("#bac6db"));
    t.rect(11, 7, 10, 2, hex("#bac6db"));
    t.rect(19, 7, 2, 5, hex("#bac6db"));
  });

  // 16: campfire (Cozy Fire rest)
  cell(16, (t) => {
    // Stone ring & crossed logs
    t.ellipse(16, 25, 10, 3, hex("#6b6560"));
    t.line(8, 25, 24, 21, hex("#6e4423"));
    t.line(8, 24, 24, 20, hex("#8a572f"));
    t.line(8, 21, 24, 25, hex("#5c361a"));
    t.line(8, 20, 24, 24, hex("#7d4d27"));
    // Outer orange flame
    t.ellipse(16, 17, 8, 7, hex("#ff5e1a"));
    t.ellipse(16, 12, 5, 5, hex("#ff6e1f"));
    t.rect(14, 6, 4, 5, hex("#ff7f24"));
    // Mid golden flame
    t.ellipse(16, 18, 5, 5, hex("#ffae2b"));
    t.ellipse(16, 14, 3, 4, hex("#ffc83d"));
    // Bright core + sparks
    t.ellipse(16, 19, 3, 3, hex("#fff49c"));
    t.rect(10, 8, 2, 2, hex("#ffe26a"));
    t.rect(22, 6, 2, 2, hex("#ffae2b"));
  });

  // 17: wind (Right-facing side-profile aviator goggle + leather strap + streaming red scarf for fly_side flight!)
  cell(17, (t) => {
    // Leather strap wrapping backward along the side-profile head
    t.rect(6, 14, 13, 3, hex("#6e4423"));
    t.rect(7, 14, 10, 1, hex("#8f5c30"));
    // Snug single brass-rimmed side-profile goggle lens over the eye
    t.ellipse(20, 15, 4.2, 4.2, hex("#d9a236"));
    t.ellipse(20, 15, 2.6, 2.6, hex("#7be3ff"));
    t.rect(19, 13, 2, 2, hex("#ffffff"));
    // Wind-blown red aviator scarf trailing backward-left + speed streak
    t.rect(4, 21, 12, 3, hex("#e64545"));
    t.rect(2, 23, 8, 2, hex("#ff7373"));
    t.rect(6, 19, 6, 1, hex("#d6f6ff"));
  });

  // 18: lifering (Little wooden boat hull with a tiny life preserver on the side!)
  cell(18, (t) => {
    // Wooden boat hull (wide top gunwale tapering to keel)
    t.rect(3, 14, 26, 3, hex("#b87a40"));
    t.rect(4, 17, 24, 3, hex("#945b2b"));
    t.rect(6, 20, 20, 3, hex("#7a4820"));
    t.rect(9, 23, 14, 2, hex("#5c3416"));
    // Plank highlight
    t.rect(5, 15, 22, 1, hex("#d99c5b"));
    // Tiny orange-and-white life preserver hanging on the side of the boat
    t.ellipse(16, 19, 3, 3, hex("#ff5926"));
    t.rect(15, 18, 2, 2, hex("#7a4820"));
    t.rect(15, 16, 2, 1, hex("#fff7eb"));
    t.rect(15, 21, 2, 1, hex("#fff7eb"));
    t.rect(13, 18, 1, 2, hex("#fff7eb"));
    t.rect(18, 18, 1, 2, hex("#fff7eb"));
    // Subtle white sea foam ripples along the waterline
    t.rect(5, 25, 22, 2, hex("#d6f5ff"));
  });

  // 19: bubbles (Right-facing side-profile diving mask + crisp yellow snorkel rising behind head + floating bubbles, #382, #456)
  cell(19, (t) => {
    // Dark navy mask strap wrapping back around head
    t.rect(6, 20, 10, 3, hex("#162b4d"));
    t.rect(7, 21, 8, 1, hex("#2b6cb0"));
    // Crisp dark-rimmed diving mask & bright aqua glass lens centered over right-facing eye
    t.rect(15, 17, 10, 8, hex("#162b4d"));
    t.rect(16, 18, 8, 6, hex("#2b6cb0"));
    t.rect(17, 19, 6, 4, hex("#7ef0ff"));
    t.rect(18, 19, 2, 2, hex("#ffffff"));
    // Golden-yellow snorkel tube sweeping back from mouthpiece and rising cleanly behind the head
    t.rect(9, 25, 11, 3, hex("#d48c00"));
    t.rect(10, 25, 9, 2, hex("#ffd93d"));
    t.rect(7, 9, 4, 18, hex("#d48c00"));
    t.rect(8, 9, 2, 17, hex("#ffd93d"));
    // High-contrast orange dry-top valve rising well clear above head outline
    t.rect(6, 7, 5, 3, hex("#ff5a1f"));
    t.rect(7, 7, 3, 1, hex("#ff9e66"));
    // Crisp floating air bubbles well above the snorkel tip in open water
    t.ellipse(7, 3, 2, 2, hex("#4cc3f7"));
    t.rect(6, 2, 2, 2, hex("#e0fbff"));
    t.set(6, 2, ...hex("#ffffff"));
    t.ellipse(14, 4, 2, 2, hex("#4cc3f7"));
    t.rect(13, 3, 2, 2, hex("#e0fbff"));
    t.set(13, 3, ...hex("#ffffff"));
    t.ellipse(2, 6, 1.5, 1.5, hex("#8ce8ff"));
    t.set(2, 5, ...hex("#ffffff"));
  });

  // 20: stealth (Shadow puff + sneaky eyes)
  cell(20, (t) => {
    t.ellipse(12, 16, 6, 5, hex("#3b3759"));
    t.ellipse(20, 16, 6, 5, hex("#2d2945"));
    t.ellipse(16, 13, 7, 5, hex("#4a456e"));
    // Sneaky glowing eyes
    t.rect(11, 15, 3, 2, hex("#ffe26a"));
    t.rect(18, 15, 3, 2, hex("#ffe26a"));
  });

  // 21: hearth (Blue swirling Hearthstone rune)
  cell(21, (t) => {
    t.ellipse(16, 17, 9, 10, hex("#c9d4e3"));
    t.ellipse(15, 16, 7, 8, hex("#e6eef7"));
    // Glowing blue swirl
    t.ellipse(16, 17, 5, 5, hex("#33a8ff"));
    t.ellipse(16, 17, 3, 3, hex("#8ce0ff"));
    t.rect(15, 16, 2, 2, hex("#ffffff"));
    t.rect(16, 11, 4, 2, hex("#33a8ff"));
    t.rect(12, 21, 4, 2, hex("#33a8ff"));
  });

  // 22: mail (Parchment envelope + wax seal)
  cell(22, (t) => {
    t.rect(6, 10, 20, 14, hex("#f5e6c4"));
    t.rect(7, 11, 18, 12, hex("#fff5dc"));
    t.line(6, 10, 16, 18, hex("#c9b086"));
    t.line(25, 10, 16, 18, hex("#c9b086"));
    t.ellipse(16, 17, 3, 3, hex("#d93232"));
    t.rect(15, 16, 2, 1, hex("#ff8080"));
  });

  // 23: coin (Gold coin for AH / Vendor)
  cell(23, (t) => {
    t.ellipse(16, 16, 8, 9, hex("#d9981e"));
    t.ellipse(16, 16, 6, 7, hex("#ffd233"));
    t.rect(14, 11, 3, 10, hex("#fff099"));
    t.rect(11, 12, 2, 3, hex("#ffffff"));
    // Sparkle corner
    t.rect(23, 7, 3, 1, hex("#ffffff"));
    t.rect(24, 6, 1, 3, hex("#ffffff"));
  });

  // 24: gear_tank (Winged steel battle helm + mini buckler crest)
  cell(24, (t) => {
    // Steel dome helm
    t.ellipse(16, 18, 9, 7, hex("#8a97ad"));
    t.ellipse(15, 16, 7, 5, hex("#b6c4db"));
    t.rect(14, 10, 4, 14, hex("#e8b83a")); // golden crest
    t.rect(7, 21, 18, 3, hex("#6a768c")); // brow guard
    // Little side wings
    t.rect(3, 13, 4, 4, hex("#eef5ff"));
    t.rect(4, 11, 3, 3, hex("#ffffff"));
    t.rect(25, 13, 4, 4, hex("#eef5ff"));
    t.rect(25, 11, 3, 3, hex("#ffffff"));
    // Tiny buckler badge on right side
    t.ellipse(26, 24, 4, 4, hex("#8c5a2b"));
    t.ellipse(26, 24, 2, 2, hex("#e8b83a"));
  });

  // 25: gear_healer (Radiant golden healer halo + light sparkles)
  cell(25, (t) => {
    for (let y = 10; y <= 22; y++) {
      for (let x = 5; x <= 27; x++) {
        const dx = (x - 16) / 9.5;
        const dy = (y - 16) / 3.8;
        const d = Math.hypot(dx, dy);
        if (d <= 1.05 && d >= 0.62) {
          t.rect(x, y, 1, 1, y < 16 ? hex("#fff3a6") : hex("#ffd233"));
        }
      }
    }
    // Twinkling holy light sparkles
    t.rect(6, 7, 3, 1, hex("#ffffff"));
    t.rect(7, 6, 1, 3, hex("#ffffff"));
    t.rect(23, 8, 3, 1, hex("#fff2a6"));
    t.rect(24, 7, 1, 3, hex("#fff2a6"));
    t.rect(15, 5, 2, 2, hex("#ffffff"));
  });

  // 26: gear_caster (Pointy arcane wizard hat + glowing star)
  cell(26, (t) => {
    // Wide brim
    t.ellipse(16, 22, 12, 3, hex("#3b2d75"));
    t.rect(6, 20, 20, 2, hex("#e8b83a")); // gold hatband
    // Pointed cone curving slightly right
    for (let i = 0; i < 14; i++) {
      const w = Math.max(1, Math.round(8 - i * 0.55));
      const shift = Math.round(i * 0.25);
      t.rect(16 - w + shift, 20 - i, w * 2 + 1, 1, i % 3 === 0 ? hex("#4d3b94") : hex("#3b2d75"));
    }
    // Glowing cyan arcane star on hat front
    t.rect(14, 15, 3, 1, hex("#7be8ff"));
    t.rect(15, 14, 1, 3, hex("#ffffff"));
    // Tip sparkle
    t.rect(21, 5, 2, 2, hex("#ffe45c"));
  });

  // 27: gear_hunter (Feathered green ranger cap + crimson feather)
  cell(27, (t) => {
    // Forest-green ranger hood/cap
    t.ellipse(15, 19, 9, 6, hex("#2d6e3e"));
    t.ellipse(14, 17, 7, 4, hex("#3f8f52"));
    t.rect(6, 21, 18, 3, hex("#593a20")); // leather trim
    t.rect(13, 21, 4, 3, hex("#d9a236")); // brass clasp
    // Bold crimson feather tucked on right
    t.line(21, 18, 27, 8, hex("#e63946"));
    t.line(22, 18, 28, 9, hex("#ff6b6b"));
    t.rect(26, 7, 2, 2, hex("#fff2cc"));
  });

  // 28: gear_dualwield (Crimson rogue bandana + glinting twin daggers)
  cell(28, (t) => {
    // Crimson headband + trailing knot tails
    t.rect(6, 17, 18, 5, hex("#b8252f"));
    t.rect(7, 18, 16, 2, hex("#e63946"));
    t.rect(24, 18, 4, 2, hex("#991c24"));
    t.rect(26, 20, 3, 3, hex("#b8252f"));
    t.rect(23, 21, 3, 3, hex("#e63946"));
    // Crossed mini steel daggers crest on center
    t.line(11, 12, 20, 21, hex("#d9e4f5"));
    t.line(20, 12, 11, 21, hex("#d9e4f5"));
    t.rect(10, 11, 2, 2, hex("#ffffff"));
    t.rect(20, 11, 2, 2, hex("#ffffff"));
  });

  // 29: gear_twohand (Horned iron berserker helm + gold trim)
  cell(29, (t) => {
    // Iron dome
    t.ellipse(16, 19, 9, 6, hex("#5c6370"));
    t.ellipse(16, 17, 7, 4, hex("#7d8696"));
    t.rect(7, 21, 18, 3, hex("#d9a236")); // gold rim
    t.rect(15, 13, 2, 11, hex("#d9a236")); // noseguard
    // Curved ivory horns on both sides
    t.rect(4, 15, 4, 3, hex("#f5ebd6"));
    t.rect(3, 12, 3, 4, hex("#ffffff"));
    t.rect(4, 10, 2, 2, hex("#e3d4b8"));
    t.rect(24, 15, 4, 3, hex("#f5ebd6"));
    t.rect(26, 12, 3, 4, hex("#ffffff"));
    t.rect(26, 10, 2, 2, hex("#e3d4b8"));
  });

  // 30: food_bowl (Carved oak & brass WoW pet food bowl heaped with savory treats + warm steam)
  cell(30, (t) => {
    // Ground shadow
    t.ellipse(16, 28, 12, 2, hex("#1a1410", 140));
    // Savory mound of roasted meat chunks & golden kibble peeking above the rim
    t.ellipse(16, 17, 9, 5, hex("#8f4620"));
    t.ellipse(13, 16, 4, 3, hex("#b85d28"));
    t.ellipse(19, 16, 4, 3, hex("#c96b2e"));
    t.ellipse(16, 14, 4, 3, hex("#d9843b"));
    // Tiny sticking-out roasted drumstick bone tip on right
    t.line(20, 14, 24, 10, hex("#f5ebd6"));
    t.rect(23, 9, 2, 2, hex("#ffffff"));
    t.rect(24, 10, 2, 2, hex("#e3d4b8"));
    // Carved oak & antique brass bowl body
    t.ellipse(16, 25, 11, 3, hex("#3b2412"));
    t.rect(5, 19, 22, 6, hex("#6b3f1d"));
    t.rect(6, 20, 20, 5, hex("#854f25"));
    t.rect(7, 21, 18, 2, hex("#a36331"));
    // Brass rim band & tiny paw/shield emblem on front
    t.rect(4, 18, 24, 2, hex("#d49e39"));
    t.rect(5, 18, 22, 1, hex("#f2cf7b"));
    t.rect(14, 22, 4, 3, hex("#d49e39"));
    t.rect(15, 23, 2, 1, hex("#fae08c"));
    // Soft warm steam wisps rising above
    t.rect(11, 9, 1, 3, hex("#fff5d6", 170));
    t.rect(12, 7, 1, 2, hex("#fff5d6", 130));
    t.rect(17, 8, 1, 3, hex("#fff5d6", 170));
    t.rect(16, 6, 1, 2, hex("#fff5d6", 130));
  });

  // 31: water_bowl (Matching carved oak & brass pet water bowl brimming with sparkling blue water)
  cell(31, (t) => {
    // Ground shadow
    t.ellipse(16, 28, 12, 2, hex("#1a1410", 140));
    // Shimmering crystal-blue water surface inside the bowl
    t.ellipse(16, 18, 10, 3, hex("#2b8be0"));
    t.ellipse(16, 17, 9, 2, hex("#59b8ff"));
    t.rect(10, 17, 5, 1, hex("#c2ebff"));
    t.rect(18, 18, 4, 1, hex("#ffffff"));
    // Carved oak & antique brass bowl body
    t.ellipse(16, 25, 11, 3, hex("#3b2412"));
    t.rect(5, 19, 22, 6, hex("#6b3f1d"));
    t.rect(6, 20, 20, 5, hex("#854f25"));
    t.rect(7, 21, 18, 2, hex("#a36331"));
    // Brass rim band & water-drop crest
    t.rect(4, 18, 24, 2, hex("#d49e39"));
    t.rect(5, 18, 22, 1, hex("#f2cf7b"));
    t.rect(15, 22, 2, 3, hex("#7be3ff"));
    // Tiny sparkling water droplets splashing above
    t.rect(12, 11, 2, 2, hex("#9be2ff"));
    t.rect(12, 11, 1, 1, hex("#ffffff"));
    t.rect(20, 12, 2, 2, hex("#7be3ff"));
    t.rect(16, 9, 1, 2, hex("#d6f5ff"));
  });

  // 32: craft_smith (Wind-up: wrought-iron anvil + smithing hammer raised ready to strike)
  cell(32, (t) => {
    t.ellipse(16, 28, 12, 2, hex("#1a1410", 140));
    t.rect(7, 24, 18, 3, hex("#3c404a"));
    t.rect(11, 20, 10, 4, hex("#4e5461"));
    t.rect(5, 16, 21, 4, hex("#5e6575"));
    t.rect(3, 16, 4, 2, hex("#7d8596"));
    t.rect(6, 15, 19, 2, hex("#9aa3b5"));
    // Raised hammer poised high above anvil
    t.line(8, 10, 19, 4, hex("#8a572f"));
    t.line(8, 11, 19, 5, hex("#6b3f1d"));
    t.rect(16, 2, 7, 5, hex("#5e6575"));
    t.rect(17, 3, 5, 2, hex("#b8c2d6"));
  });

  // 33: craft_tailor (Poise: folded cloth + crimson spool + silver needle lifted high)
  cell(33, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 140));
    t.rect(4, 19, 14, 8, hex("#d8e3f2"));
    t.rect(5, 20, 12, 6, hex("#eef4fc"));
    t.rect(5, 23, 12, 1, hex("#b4c5de"));
    t.rect(16, 13, 10, 2, hex("#8a572f"));
    t.rect(16, 25, 10, 2, hex("#8a572f"));
    t.rect(17, 15, 8, 10, hex("#b8252f"));
    t.rect(18, 16, 6, 8, hex("#e63946"));
    t.rect(18, 18, 6, 1, hex("#ff7582"));
    t.rect(18, 21, 6, 1, hex("#ff7582"));
    t.line(7, 14, 19, 4, hex("#d9e4f5"));
    t.rect(18, 4, 2, 2, hex("#ffffff"));
    t.line(19, 6, 25, 10, hex("#e63946"));
    t.line(25, 10, 24, 15, hex("#e63946"));
  });

  // 34: craft_alchemy (Poise: bubbling cauldron + wooden spoon right + rising emerald bubbles)
  cell(34, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 140));
    t.rect(8, 25, 3, 3, hex("#2b2e36"));
    t.rect(21, 25, 3, 3, hex("#2b2e36"));
    t.ellipse(16, 21, 10, 6, hex("#2b2e36"));
    t.ellipse(15, 20, 8, 5, hex("#3f4452"));
    t.rect(11, 19, 3, 3, hex("#60677a"));
    t.rect(6, 14, 20, 3, hex("#2b2e36"));
    t.rect(7, 14, 18, 1, hex("#596073"));
    t.ellipse(16, 14, 8, 2, hex("#2ec45c"));
    t.ellipse(16, 13, 6, 2, hex("#69f08a"));
    // Wooden stirring spoon poised right
    t.line(18, 13, 24, 6, hex("#8a572f"));
    t.line(19, 13, 25, 7, hex("#a36b3b"));
    t.ellipse(12, 9, 2, 2, hex("#52e078"));
    t.rect(11, 8, 1, 1, hex("#e6ffed"));
    t.rect(15, 10, 2, 2, hex("#8cffaa"));
  });

  // 35: craft_cooking (Simmer: cast-iron stew pot over embers + ladle right + light steam)
  cell(35, (t) => {
    t.ellipse(16, 27, 11, 2, hex("#5c2610"));
    t.rect(9, 25, 4, 2, hex("#ff6e1f"));
    t.rect(15, 26, 5, 2, hex("#ffae2b"));
    t.rect(20, 25, 3, 2, hex("#ff5e1a"));
    t.rect(4, 17, 3, 3, hex("#3c404a"));
    t.rect(25, 17, 3, 3, hex("#3c404a"));
    t.rect(6, 16, 20, 9, hex("#343842"));
    t.rect(7, 17, 18, 7, hex("#4a4f5e"));
    t.rect(5, 15, 22, 2, hex("#62697a"));
    t.ellipse(16, 15, 9, 2, hex("#d97828"));
    t.ellipse(15, 14, 6, 1, hex("#f5b041"));
    t.line(19, 14, 25, 7, hex("#a36331"));
    t.line(20, 14, 26, 8, hex("#7d4a22"));
    t.rect(10, 9, 1, 4, hex("#fff5d6", 180));
    t.rect(11, 7, 1, 2, hex("#fff5d6", 140));
  });

  // 36: craft_engineer (Poise: interlocking brass & steel cogs at angle 0 + tiny glint)
  cell(36, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 130));
    t.ellipse(13, 19, 8, 8, hex("#8f6524"));
    t.ellipse(13, 19, 6, 6, hex("#d49e39"));
    t.ellipse(13, 19, 3, 3, hex("#2b241d"));
    t.rect(12, 9, 3, 3, hex("#d49e39"));
    t.rect(12, 26, 3, 3, hex("#8f6524"));
    t.rect(3, 18, 3, 3, hex("#d49e39"));
    t.rect(20, 18, 3, 3, hex("#d49e39"));
    t.ellipse(22, 12, 5, 5, hex("#7d8596"));
    t.ellipse(22, 12, 3, 3, hex("#b8c2d6"));
    t.rect(21, 11, 2, 2, hex("#2b241d"));
    t.rect(21, 5, 2, 2, hex("#b8c2d6"));
    t.rect(27, 11, 2, 2, hex("#b8c2d6"));
    t.rect(18, 14, 2, 2, hex("#7be8ff"));
  });

  // 37: craft_enchant (Poise: floating violet enchanting crystal low + gentle motes)
  cell(37, (t) => {
    t.ellipse(16, 28, 9, 2, hex("#2c164a", 140));
    for (let dy = -8; dy <= 8; dy++) {
      const halfW = Math.max(1, Math.round(6.5 - Math.abs(dy) * 0.72));
      t.rect(16 - halfW, 17 + dy, halfW * 2, 1, dy < 0 ? hex("#9b4dff") : hex("#6d28c9"));
    }
    for (let dy = -5; dy <= 5; dy++) {
      const halfW = Math.max(1, Math.round(3.2 - Math.abs(dy) * 0.55));
      t.rect(15 - halfW, 16 + dy, halfW * 2, 1, dy < 0 ? hex("#d5a6ff") : hex("#b575ff"));
    }
    t.rect(14, 12, 2, 3, hex("#ffffff"));
    t.rect(7, 13, 2, 2, hex("#ffe45c"));
    t.rect(23, 19, 2, 2, hex("#7be8ff"));
  });

  // 38: craft_smith_2 (STRIKE: hammer slamming flat onto anvil + bright orange/gold forge sparks!)
  cell(38, (t) => {
    t.ellipse(16, 28, 12, 2, hex("#1a1410", 140));
    t.rect(7, 24, 18, 3, hex("#3c404a"));
    t.rect(11, 20, 10, 4, hex("#4e5461"));
    t.rect(5, 16, 21, 4, hex("#5e6575"));
    t.rect(3, 16, 4, 2, hex("#7d8596"));
    t.rect(6, 15, 19, 2, hex("#b8c2d6"));
    // Hammer head striking down directly on the anvil face!
    t.line(4, 12, 13, 13, hex("#8a572f"));
    t.line(4, 13, 13, 14, hex("#6b3f1d"));
    t.rect(12, 10, 7, 5, hex("#5e6575"));
    t.rect(13, 11, 5, 2, hex("#d4deed"));
    // Bright impact flash & flying forge sparks!
    t.rect(14, 14, 4, 2, hex("#ffffff"));
    t.rect(10, 8, 2, 2, hex("#ffe45c"));
    t.rect(20, 9, 2, 2, hex("#ffe45c"));
    t.rect(7, 5, 2, 2, hex("#ff8826"));
    t.rect(23, 6, 2, 2, hex("#ff8826"));
    t.rect(16, 4, 2, 2, hex("#fff5b8"));
    t.rect(25, 11, 2, 2, hex("#ffae2b"));
  });

  // 39: craft_tailor_2 (STITCH: silver needle dipped into cloth + bright crimson stitch & sparkle)
  cell(39, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 140));
    t.rect(4, 19, 14, 8, hex("#d8e3f2"));
    t.rect(5, 20, 12, 6, hex("#eef4fc"));
    t.rect(5, 23, 12, 1, hex("#b4c5de"));
    // Fresh crimson stitches along cloth
    t.rect(7, 21, 2, 1, hex("#e63946"));
    t.rect(11, 21, 2, 1, hex("#e63946"));
    t.rect(16, 13, 10, 2, hex("#8a572f"));
    t.rect(16, 25, 10, 2, hex("#8a572f"));
    t.rect(17, 15, 8, 10, hex("#b8252f"));
    t.rect(18, 16, 6, 8, hex("#e63946"));
    t.rect(18, 18, 6, 1, hex("#ff7582"));
    t.rect(18, 21, 6, 1, hex("#ff7582"));
    // Needle plunged down into cloth
    t.line(10, 20, 15, 9, hex("#d9e4f5"));
    t.rect(14, 9, 2, 2, hex("#ffffff"));
    t.line(15, 10, 23, 13, hex("#ff4d5a"));
    // Crisp stitch sparkle
    t.rect(8, 15, 3, 1, hex("#ffffff"));
    t.rect(9, 14, 1, 3, hex("#ffe45c"));
  });

  // 40: craft_alchemy_2 (STIR + POP: spoon swept left + glowing emerald bubble pop!)
  cell(40, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 140));
    t.rect(8, 25, 3, 3, hex("#2b2e36"));
    t.rect(21, 25, 3, 3, hex("#2b2e36"));
    t.ellipse(16, 21, 10, 6, hex("#2b2e36"));
    t.ellipse(15, 20, 8, 5, hex("#3f4452"));
    t.rect(11, 19, 3, 3, hex("#60677a"));
    t.rect(6, 14, 20, 3, hex("#2b2e36"));
    t.rect(7, 14, 18, 1, hex("#596073"));
    t.ellipse(16, 14, 8, 2, hex("#3dd167"));
    t.ellipse(16, 13, 6, 2, hex("#8cffaa"));
    // Spoon swept left stirring the brew
    t.line(14, 13, 8, 6, hex("#8a572f"));
    t.line(13, 13, 7, 7, hex("#a36b3b"));
    // Big bursting emerald bubble + glowing mist droplets
    t.ellipse(19, 7, 3, 3, hex("#52e078"));
    t.rect(18, 6, 2, 1, hex("#ffffff"));
    t.rect(13, 5, 2, 2, hex("#8cffaa"));
    t.rect(24, 9, 2, 2, hex("#69f08a"));
    t.rect(16, 9, 3, 1, hex("#ffffff"));
  });

  // 41: craft_cooking_2 (STIR + SIZZLE: ladle swept left + bright embers + rich steam puffs)
  cell(41, (t) => {
    t.ellipse(16, 27, 11, 2, hex("#6e2c10"));
    t.rect(8, 25, 5, 2, hex("#ff8826"));
    t.rect(14, 26, 6, 2, hex("#ffe45c"));
    t.rect(20, 25, 4, 2, hex("#ff6e1f"));
    t.rect(4, 17, 3, 3, hex("#3c404a"));
    t.rect(25, 17, 3, 3, hex("#3c404a"));
    t.rect(6, 16, 20, 9, hex("#343842"));
    t.rect(7, 17, 18, 7, hex("#4a4f5e"));
    t.rect(5, 15, 22, 2, hex("#62697a"));
    t.ellipse(16, 15, 9, 2, hex("#e88a2e"));
    t.ellipse(16, 14, 6, 1, hex("#ffd266"));
    // Ladle swept left
    t.line(13, 14, 7, 7, hex("#a36331"));
    t.line(12, 14, 6, 8, hex("#7d4a22"));
    // Billowing savory steam puffs
    t.rect(14, 8, 2, 4, hex("#fff5d6", 200));
    t.rect(15, 5, 2, 3, hex("#ffffff", 160));
    t.rect(20, 7, 2, 4, hex("#fff5d6", 200));
    t.rect(19, 4, 2, 2, hex("#ffffff", 150));
  });

  // 42: craft_engineer_2 (TURN + SPARK: cogs rotated 45° + bright electric blue spark flare!)
  cell(42, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 130));
    t.ellipse(13, 19, 8, 8, hex("#8f6524"));
    t.ellipse(13, 19, 6, 6, hex("#d49e39"));
    t.ellipse(13, 19, 3, 3, hex("#2b241d"));
    // Diagonal gear teeth (rotated 45 deg)
    t.rect(6, 12, 3, 3, hex("#f0cf7b"));
    t.rect(18, 12, 3, 3, hex("#d49e39"));
    t.rect(6, 24, 3, 3, hex("#8f6524"));
    t.rect(18, 24, 3, 3, hex("#8f6524"));
    t.ellipse(22, 12, 5, 5, hex("#7d8596"));
    t.ellipse(22, 12, 3, 3, hex("#b8c2d6"));
    t.rect(21, 11, 2, 2, hex("#2b241d"));
    t.rect(17, 7, 2, 2, hex("#d9e4f5"));
    t.rect(26, 7, 2, 2, hex("#b8c2d6"));
    t.rect(26, 16, 2, 2, hex("#b8c2d6"));
    // Electric blue/white tinker spark flare
    t.rect(15, 13, 7, 1, hex("#7be8ff"));
    t.rect(18, 10, 1, 7, hex("#7be8ff"));
    t.rect(17, 12, 3, 3, hex("#ffffff"));
    t.rect(14, 9, 2, 2, hex("#ffe45c"));
  });

  // 43: craft_enchant_2 (CHANNEL: crystal levitating higher + radiant arcane burst!)
  cell(43, (t) => {
    t.ellipse(16, 28, 7, 2, hex("#4b2380", 160));
    for (let dy = -9; dy <= 9; dy++) {
      const halfW = Math.max(1, Math.round(7 - Math.abs(dy) * 0.72));
      t.rect(16 - halfW, 14 + dy, halfW * 2, 1, dy < 0 ? hex("#b875ff") : hex("#8538eb"));
    }
    for (let dy = -6; dy <= 5; dy++) {
      const halfW = Math.max(1, Math.round(3.8 - Math.abs(dy) * 0.55));
      t.rect(15 - halfW, 13 + dy, halfW * 2, 1, dy < 0 ? hex("#f0dcff") : hex("#d5a6ff"));
    }
    t.rect(14, 9, 3, 4, hex("#ffffff"));
    // Radiant golden & cyan arcane star bursts
    t.rect(5, 9, 5, 1, hex("#ffe45c"));
    t.rect(7, 7, 1, 5, hex("#ffffff"));
    t.rect(22, 15, 5, 1, hex("#7be8ff"));
    t.rect(24, 13, 1, 5, hex("#ffffff"));
    t.rect(7, 21, 3, 1, hex("#e3a6ff"));
    t.rect(8, 20, 1, 3, hex("#ffffff"));
    t.rect(22, 6, 2, 2, hex("#ffe45c"));
  });

  // 44: gather_mining (Poise: rocky copper/gold ore vein + mini pickaxe raised high)
  cell(44, (t) => {
    t.ellipse(16, 28, 12, 2, hex("#1a1410", 140));
    // Rocky ore boulder
    t.ellipse(16, 22, 11, 6, hex("#4a4e57"));
    t.ellipse(15, 20, 9, 5, hex("#686e7a"));
    t.ellipse(13, 18, 5, 3, hex("#868e9e"));
    // Embedded copper & gold ore veins
    t.rect(10, 20, 4, 3, hex("#d97b36"));
    t.rect(11, 20, 2, 1, hex("#ffd266"));
    t.rect(18, 19, 4, 3, hex("#e8b83a"));
    t.rect(19, 19, 2, 1, hex("#fff2a6"));
    t.rect(15, 23, 3, 2, hex("#c96b2e"));
    // Mini pickaxe raised high above boulder
    t.line(8, 12, 18, 4, hex("#8a572f"));
    t.line(8, 13, 18, 5, hex("#6b3f1d"));
    t.line(14, 3, 22, 7, hex("#9aa3b5"));
    t.line(15, 2, 23, 6, hex("#d4deed"));
  });

  // 45: gather_herb (Poise: blooming Azerothian Peacebloom/Silverleaf herb bush)
  cell(45, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 130));
    // Lush layered foliage leaves
    t.ellipse(16, 23, 10, 5, hex("#236e38"));
    t.ellipse(11, 20, 5, 4, hex("#328f48"));
    t.ellipse(21, 20, 5, 4, hex("#2b7d3f"));
    t.ellipse(16, 19, 6, 4, hex("#46b058"));
    // Tall stems & Peacebloom blossoms
    t.rect(11, 12, 2, 7, hex("#328f48"));
    t.rect(16, 9, 2, 10, hex("#46b058"));
    t.rect(21, 13, 2, 6, hex("#328f48"));
    t.ellipse(11, 11, 3, 3, hex("#eef7ff"));
    t.rect(11, 11, 2, 2, hex("#ffd84d"));
    t.ellipse(17, 8, 3, 3, hex("#ffffff"));
    t.rect(16, 8, 2, 2, hex("#ffe45c"));
    t.ellipse(22, 12, 3, 2, hex("#9be8ff"));
    t.rect(21, 12, 2, 1, hex("#ffffff"));
  });

  // 46: gather_skinning (Poise: rough tan leather pelt + glinting steel skinning knife)
  cell(46, (t) => {
    t.ellipse(16, 28, 12, 2, hex("#1a1410", 130));
    // Spread leather hide pelt
    t.ellipse(16, 22, 11, 5, hex("#7d4d27"));
    t.ellipse(16, 21, 9, 4, hex("#a86a38"));
    t.ellipse(15, 20, 6, 2, hex("#c9884f"));
    t.rect(6, 24, 3, 2, hex("#7d4d27"));
    t.rect(23, 24, 3, 2, hex("#7d4d27"));
    // Skinning knife poised above
    t.line(8, 12, 14, 15, hex("#5c361a"));
    t.line(14, 15, 23, 8, hex("#b8c2d6"));
    t.line(15, 14, 24, 7, hex("#eef5ff"));
    t.rect(23, 6, 2, 2, hex("#ffffff"));
  });

  // 47: gather_mining_2 (STRIKE: pickaxe hitting ore vein + flying rock chips & metallic sparks!)
  cell(47, (t) => {
    t.ellipse(16, 28, 12, 2, hex("#1a1410", 140));
    t.ellipse(16, 22, 11, 6, hex("#4a4e57"));
    t.ellipse(15, 20, 9, 5, hex("#686e7a"));
    t.ellipse(13, 18, 5, 3, hex("#868e9e"));
    t.rect(10, 20, 4, 3, hex("#e88a36"));
    t.rect(11, 20, 2, 1, hex("#fff2a6"));
    t.rect(18, 19, 4, 3, hex("#ffd233"));
    t.rect(19, 19, 2, 1, hex("#ffffff"));
    // Pickaxe swung down into boulder!
    t.line(4, 13, 14, 16, hex("#8a572f"));
    t.line(4, 14, 14, 17, hex("#6b3f1d"));
    t.line(13, 12, 17, 19, hex("#d4deed"));
    // Impact flash, sparks & flying ore chips
    t.rect(15, 15, 3, 3, hex("#ffffff"));
    t.rect(11, 9, 2, 2, hex("#ffe45c"));
    t.rect(21, 9, 2, 2, hex("#ffe45c"));
    t.rect(16, 5, 2, 2, hex("#ff9e2b"));
    t.rect(8, 6, 2, 2, hex("#868e9e"));
    t.rect(24, 12, 2, 2, hex("#e8b83a"));
  });

  // 48: gather_herb_2 (PLUCK: herb sprig lifted with fluttering petals & emerald sparkles!)
  cell(48, (t) => {
    t.ellipse(16, 28, 10, 2, hex("#1a1410", 120));
    // Lower leaves rustling
    t.ellipse(16, 24, 9, 4, hex("#236e38"));
    t.ellipse(12, 22, 4, 3, hex("#328f48"));
    t.ellipse(20, 22, 4, 3, hex("#328f48"));
    // Plucked glowing herb rising up!
    t.line(16, 20, 15, 8, hex("#52e078"));
    t.line(17, 20, 16, 8, hex("#328f48"));
    t.ellipse(12, 14, 3, 2, hex("#69f08a"));
    t.ellipse(20, 13, 3, 2, hex("#69f08a"));
    t.ellipse(15, 7, 4, 3, hex("#ffffff"));
    t.rect(14, 7, 2, 2, hex("#ffe45c"));
    // Fluttering petals & emerald sparkles
    t.rect(6, 10, 3, 1, hex("#8cffaa"));
    t.rect(7, 9, 1, 3, hex("#ffffff"));
    t.rect(23, 8, 3, 1, hex("#ffe45c"));
    t.rect(24, 7, 1, 3, hex("#ffffff"));
    t.rect(8, 18, 2, 2, hex("#eef7ff"));
    t.rect(23, 17, 2, 2, hex("#9be8ff"));
  });

  // 49: gather_skinning_2 (FINISH: neatly rolled leather hide tied with twine + golden sparkle!)
  cell(49, (t) => {
    t.ellipse(16, 28, 11, 2, hex("#1a1410", 130));
    // Rolled tan leather cylinder
    t.rect(7, 17, 18, 9, hex("#7d4d27"));
    t.rect(8, 18, 16, 7, hex("#b87a40"));
    t.rect(8, 18, 16, 3, hex("#d99c5b"));
    // Spiral rolled end on left
    t.ellipse(7, 21, 3, 4, hex("#5c361a"));
    t.ellipse(7, 21, 2, 3, hex("#c9884f"));
    t.rect(6, 21, 2, 1, hex("#5c361a"));
    // Twine tie band around middle
    t.rect(15, 16, 3, 11, hex("#f5e3ba"));
    t.rect(16, 16, 1, 11, hex("#cfa86b"));
    // Crisp golden completion sparkles
    t.rect(10, 9, 5, 1, hex("#ffe45c"));
    t.rect(12, 7, 1, 5, hex("#ffffff"));
    t.rect(22, 11, 3, 1, hex("#fff5b8"));
    t.rect(23, 10, 1, 3, hex("#ffffff"));
  });

  // 50: holiday_winter_hat (Cozy red-and-white Feast of Winter Veil Santa hat with fluffy pom-pom)
  cell(50, (t) => {
    // Crimson cap curving gracefully to the right
    for (let i = 0; i < 12; i++) {
      const w = Math.max(2, Math.round(9 - i * 0.6));
      const shift = Math.round(i * 0.45);
      t.rect(15 - w + shift, 20 - i, w * 2, 1, i % 3 === 0 ? hex("#b82028") : hex("#d92b34"));
    }
    // Bright crimson highlight along left ridge
    t.rect(11, 14, 3, 5, hex("#f0464e"));
    t.rect(13, 11, 3, 4, hex("#f0464e"));
    // Drooping tip on right
    t.rect(22, 11, 4, 4, hex("#d92b34"));
    t.rect(24, 14, 3, 3, hex("#b82028"));
    // Fluffy white fur trim band along base
    t.ellipse(15, 22, 11, 3, hex("#e3ecf5"));
    t.rect(5, 20, 20, 3, hex("#ffffff"));
    t.rect(7, 23, 16, 1, hex("#c9d8e8"));
    // Fluffy white pom-pom dangling on right tip
    t.ellipse(26, 17, 3, 3, hex("#ffffff"));
    t.rect(25, 16, 2, 2, hex("#eef5ff"));
  });

  // 51: holiday_gingerbread (Festive Winter Veil gingerbread cookie with icing & mini candy cane)
  cell(51, (t) => {
    // Warm baked gingerbread cookie silhouette (head, arms, torso, legs)
    t.ellipse(14, 10, 4, 4, hex("#b86b2e"));
    t.ellipse(14, 10, 3, 3, hex("#cf7e3a"));
    t.rect(6, 14, 16, 4, hex("#b86b2e"));
    t.rect(7, 15, 14, 2, hex("#cf7e3a"));
    t.rect(10, 14, 8, 9, hex("#b86b2e"));
    t.rect(11, 15, 6, 7, hex("#cf7e3a"));
    t.rect(9, 22, 4, 5, hex("#b86b2e"));
    t.rect(15, 22, 4, 5, hex("#b86b2e"));
    // Cute white icing eyes, smile & festive green/red buttons
    t.set(12, 9, ...hex("#ffffff"));
    t.set(16, 9, ...hex("#ffffff"));
    t.rect(12, 11, 4, 1, hex("#ffffff"));
    t.rect(13, 16, 2, 2, hex("#3dd167"));
    t.rect(13, 19, 2, 2, hex("#e63946"));
    // Mini red-and-white striped candy cane tucked on the right
    t.rect(23, 10, 2, 14, hex("#ffffff"));
    t.rect(23, 12, 2, 2, hex("#e63946"));
    t.rect(23, 16, 2, 2, hex("#e63946"));
    t.rect(23, 20, 2, 2, hex("#e63946"));
    t.rect(21, 8, 4, 2, hex("#e63946"));
    t.rect(20, 9, 2, 3, hex("#ffffff"));
  });

  // 52: tumbleweed (Cozy tangled dry-brush tumbleweed rolling across an empty shell!)
  cell(52, (t) => {
    const TWIG_DARK = hex("#7a5429");
    const TWIG_MID = hex("#a67638");
    const TWIG_LIGHT = hex("#cfa055");
    const LEAF = hex("#8a9c46");
    // Tangled circular twig bramble
    t.ellipse(16, 16, 9, 9, TWIG_DARK);
    t.ellipse(16, 16, 7, 7, TWIG_MID);
    // Airy inner gaps + crisscross dry twigs
    t.ellipse(15, 15, 4, 4, hex("#5c3d1c"));
    t.line(8, 12, 24, 20, TWIG_LIGHT);
    t.line(10, 22, 22, 10, TWIG_LIGHT);
    t.line(12, 8, 20, 24, TWIG_MID);
    t.line(8, 18, 24, 14, TWIG_DARK);
    // Little stray twigs sticking out around the circumference
    t.line(6, 14, 9, 13, TWIG_MID);
    t.line(23, 11, 26, 9, TWIG_LIGHT);
    t.line(18, 6, 19, 9, TWIG_LIGHT);
    t.line(12, 23, 10, 26, TWIG_DARK);
    t.line(23, 21, 26, 23, TWIG_DARK);
    // Two tiny dry desert leaves
    t.rect(11, 11, 2, 2, LEAF);
    t.rect(20, 18, 2, 2, LEAF);
  });

  // 53 & 54: portal_1 / portal_2 (2-frame swirling Warcraft arcane mini-portal for Shell <-> Roam transitions)
  for (let frame = 0; frame < 2; frame++) {
    cell(53 + frame, (t) => {
      const OUTER_GLOW = hex("#3a59c4", 150);
      const RIM_DARK = hex("#242a78");
      const RIM_MID = hex("#4c7ef0");
      const SWIRL_BRIGHT = hex("#7de2ff");
      const CORE_WHITE = hex("#e8fbff");
      const RUNE_GOLD = hex("#ffd966");
      const cx = 16, cy = 16;

      // Soft outer arcane aura oval
      t.ellipse(cx, cy, 11, 14, OUTER_GLOW);
      // Dark arcane portal rim
      t.ellipse(cx, cy, 9, 12, RIM_DARK);
      // Bright azure inner ring
      t.ellipse(cx, cy, 8, 11, RIM_MID);
      // Swirling cyan vortex bands (rotated by frame)
      for (let y = 5; y <= 27; y++) {
        for (let x = 8; x <= 24; x++) {
          const dx = (x - cx) / 7.2;
          const dy = (y - cy) / 10.2;
          const r = Math.sqrt(dx * dx + dy * dy);
          if (r <= 1.0 && r >= 0.22) {
            const ang = Math.atan2(dy, dx) + r * 3.4 + (frame === 1 ? Math.PI * 0.5 : 0);
            const band = Math.sin(ang * 2.0);
            if (band > 0.28) {
              t.set(x, y, ...SWIRL_BRIGHT);
            } else if (band < -0.55) {
              t.set(x, y, ...RIM_DARK);
            }
          }
        }
      }
      // Bright shimmering core
      t.ellipse(cx, cy, 3, 4, SWIRL_BRIGHT);
      t.ellipse(cx, cy, 2, 2, CORE_WHITE);

      // Orbiting golden arcane sparks (alternating positions between frame 0 & 1)
      if (frame === 0) {
        t.rect(6, 8, 2, 2, RUNE_GOLD);
        t.rect(24, 21, 2, 2, RUNE_GOLD);
        t.rect(23, 6, 1, 2, SWIRL_BRIGHT);
        t.rect(7, 23, 1, 2, SWIRL_BRIGHT);
      } else {
        t.rect(24, 9, 2, 2, RUNE_GOLD);
        t.rect(6, 21, 2, 2, RUNE_GOLD);
        t.rect(8, 5, 2, 1, SWIRL_BRIGHT);
        t.rect(22, 25, 2, 1, SWIRL_BRIGHT);
      }
    });
  }

  // 55: rotate_arrow (Curved counter-clockwise turnaround arrow for Wardrobe preview rotation; flipX for clockwise)
  cell(55, (t) => {
    const GOLD_LIGHT = hex("#fff5b8");
    const GOLD_MID = hex("#ffd954");
    const GOLD_DARK = hex("#d9981e");
    const cx = 17, cy = 17;
    // Bold ~250-degree circular arc sweeping from bottom-left -> bottom -> right -> top -> upper-left
    for (let y = 3; y <= 29; y++) {
      for (let x = 3; x <= 29; x++) {
        const dx = x - cx;
        const dy = y - cy;
        const r = Math.hypot(dx, dy);
        if (r >= 7.2 && r <= 11.4) {
          const ang = Math.atan2(dy, dx);
          if (ang <= 2.25 && ang >= -2.35) {
            const c = y < 12 ? GOLD_LIGHT : (y > 22 ? GOLD_DARK : GOLD_MID);
            t.set(x, y, ...c);
          }
        }
      }
    }
    // Crisp triangular arrowhead pointing down-left at the upper-left end of the arc:
    // Tip at (4, 15), upper barb at (5, 5), inner barb at (14, 14)
    for (let y = 5; y <= 15; y++) {
      for (let x = 4; x <= 14; x++) {
        const v0x = 10, v0y = -1;
        const v1x = 1, v1y = -10;
        const v2x = x - 4, v2y = y - 15;
        const dot00 = v0x * v0x + v0y * v0y;
        const dot01 = v0x * v1x + v0y * v1y;
        const dot02 = v0x * v2x + v0y * v2y;
        const dot11 = v1x * v1x + v1y * v1y;
        const dot12 = v1x * v2x + v1y * v2y;
        const invDen = 1 / (dot00 * dot11 - dot01 * dot01);
        const u = (dot11 * dot02 - dot01 * dot12) * invDen;
        const v = (dot00 * dot12 - dot01 * dot02) * invDen;
        if (u >= -0.02 && v >= -0.02 && (u + v) <= 1.02) {
          const c = y < 10 ? GOLD_LIGHT : (y > 13 ? GOLD_DARK : GOLD_MID);
          t.set(x, y, ...c);
        }
      }
    }
  });

  // 56: hearth_flame (Clean, unoutlined jagged pixel-art flame for Tavern Hearth & Deadmines torches, #377)
  {
    const t = new Canvas(32, 32);
    const OUTER = hex("#ff5a14");
    const MID = hex("#ff9e24");
    const CORE = hex("#ffe866");
    const HOT = hex("#fff8c4");
    t.ellipse(16, 23, 10, 6, OUTER);
    t.ellipse(10, 19, 4, 6, OUTER);
    t.rect(8, 12, 3, 5, OUTER);
    t.set(9, 10, ...OUTER);
    t.ellipse(16, 16, 5, 8, OUTER);
    t.rect(14, 7, 4, 6, OUTER);
    t.rect(15, 5, 2, 3, MID);
    t.ellipse(22, 19, 4, 6, OUTER);
    t.rect(21, 13, 3, 5, OUTER);
    t.set(22, 11, ...OUTER);
    t.ellipse(16, 23, 7, 4.5, MID);
    t.ellipse(11, 20, 2.5, 4, MID);
    t.ellipse(16, 17, 3.5, 6, MID);
    t.rect(15, 10, 2, 4, MID);
    t.ellipse(21, 20, 2.5, 4, MID);
    t.ellipse(16, 23, 4.5, 3.5, CORE);
    t.ellipse(16, 20, 2.5, 4, CORE);
    t.ellipse(16, 24, 2.5, 2, HOT);
    sheet.blit(t, (56 % 4) * 32, Math.floor(56 / 4) * 32);
  }

  // 57: tumbleseaweed (Rolling emerald kelp ball for underwater/coastal/ocean empty shell, #387)
  cell(57, (t) => {
    const KELP_DARK = hex("#18543d");
    const KELP_MID = hex("#28825a");
    const KELP_LIGHT = hex("#52b878");
    const BUBBLE = hex("#b8f2ff");
    t.ellipse(16, 16, 9, 9, KELP_DARK);
    t.ellipse(16, 16, 7, 7, KELP_MID);
    t.ellipse(15, 15, 4, 4, hex("#123d2d"));
    // Tangled curling kelp ribbons
    t.line(8, 13, 24, 19, KELP_LIGHT);
    t.line(10, 22, 22, 10, KELP_LIGHT);
    t.line(12, 8, 20, 24, KELP_MID);
    t.line(8, 18, 23, 13, KELP_DARK);
    // Wavy kelp fronds sticking out around the circumference
    t.rect(5, 14, 3, 2, KELP_LIGHT);
    t.rect(23, 10, 3, 2, KELP_LIGHT);
    t.rect(17, 5, 2, 3, KELP_MID);
    t.rect(12, 24, 3, 2, KELP_LIGHT);
    // Tiny trapped sea bubbles
    t.rect(11, 12, 2, 2, BUBBLE);
    t.set(20, 19, ...BUBBLE);
  });

  // 58: tumblesnowball (Frosty rolling snowball with ice-blue shading for snow empty shell, #387)
  cell(58, (t) => {
    const ICE_DARK = hex("#7baad4");
    const ICE_MID = hex("#b8dcf7");
    const SNOW = hex("#eaf6ff");
    const PURE = hex("#ffffff");
    t.ellipse(16, 16, 9, 9, ICE_DARK);
    t.ellipse(15, 15, 7.5, 7.5, ICE_MID);
    t.ellipse(14, 14, 6, 6, SNOW);
    t.ellipse(12, 12, 3, 2.5, PURE);
    // Crisp rolling snow texture & little frost flecks
    t.rect(18, 18, 3, 2, ICE_DARK);
    t.rect(12, 20, 2, 2, ICE_MID);
    t.rect(6, 11, 2, 2, PURE);
    t.rect(24, 19, 2, 2, SNOW);
    t.set(21, 9, ...PURE);
  });

  // 59: tumbleember (Glowing volcanic ash & ember puff for volcanic empty shell, #387)
  cell(59, (t) => {
    const ASH_DARK = hex("#3b2824");
    const ASH_MID = hex("#613b2d");
    const EMBER = hex("#ff6a1a");
    const CORE = hex("#ffd447");
    t.ellipse(16, 16, 9, 9, ASH_DARK);
    t.ellipse(16, 16, 7, 7, ASH_MID);
    // Glowing lava cracks & molten core
    t.ellipse(16, 16, 4.5, 4.5, EMBER);
    t.ellipse(15, 15, 2.5, 2.5, CORE);
    t.line(9, 14, 22, 18, EMBER);
    t.line(12, 22, 20, 10, EMBER);
    // Floating stray sparks around circumference
    t.rect(6, 12, 2, 2, EMBER);
    t.rect(23, 10, 2, 2, CORE);
    t.rect(18, 5, 2, 2, EMBER);
    t.rect(10, 23, 2, 2, CORE);
  });

  // 60: spirit_wisp (Glowing ethereal cyan soul wisp + spectral motes for Spirit death state, #394)
  {
    const t = new Canvas(32, 32);
    const AURA = [132, 224, 255, 95];
    const OUTER = [104, 204, 245, 215];
    const MID = [184, 240, 255, 240];
    const CORE = [242, 253, 255, 255];
    // Soft outer spectral glow
    t.ellipse(16, 16, 10, 11, AURA);
    // Wispy curving spectral tail rising up-right
    t.ellipse(16, 18, 6, 6, OUTER);
    t.ellipse(16, 13, 4.5, 5, OUTER);
    t.rect(14, 7, 3, 4, OUTER);
    t.rect(16, 5, 2, 3, MID);
    // Luminous inner spirit orb
    t.ellipse(16, 18, 4, 4.5, MID);
    t.ellipse(16, 14, 2.5, 3, MID);
    t.ellipse(16, 18, 2, 2.5, CORE);
    // Two tiny orbiting spirit motes
    t.rect(7, 11, 2, 2, MID);
    t.rect(24, 9, 2, 2, CORE);
    t.rect(23, 22, 2, 2, OUTER);
    sheet.blit(t, (60 % 4) * 32, Math.floor(60 / 4) * 32);
  }

  // 61: spooky_mist (Feathered, multi-tier pixel-art ground fog bank for Duskwood spooky backdrop, #408)
  {
    const t = new Canvas(32, 32);
    const WISP = [168, 198, 206, 52];
    const EDGE = [184, 214, 222, 108];
    const BODY = [204, 232, 238, 155];
    const CORE = [224, 246, 250, 190];
    // Soft outer feathered cloud halo with organic billowing humps (no hard rectangular edges)
    t.ellipse(16, 19, 14, 5.5, WISP);
    t.ellipse(10, 16, 6.5, 4.5, WISP);
    t.ellipse(21, 17, 7, 4, WISP);
    t.ellipse(15, 14, 5.5, 3.8, WISP);
    // Mid translucent fog bank
    t.ellipse(16, 19, 11.5, 4, EDGE);
    t.ellipse(11, 17, 5, 3.2, EDGE);
    t.ellipse(20, 18, 5.5, 3, EDGE);
    t.ellipse(15, 15, 4, 2.8, EDGE);
    // Wispy tapered side tendrils
    t.rect(2, 19, 4, 2, WISP);
    t.rect(26, 20, 4, 2, WISP);
    t.rect(4, 17, 3, 2, EDGE);
    t.rect(24, 18, 3, 2, EDGE);
    // Soft inner mist body & core highlights
    t.ellipse(15, 19, 8.5, 2.8, BODY);
    t.ellipse(11, 18, 3.5, 2, BODY);
    t.ellipse(19, 19, 4, 2, BODY);
    t.ellipse(15, 18, 5.5, 1.8, CORE);
    t.ellipse(12, 17, 2.2, 1.2, CORE);
    sheet.blit(t, (61 % 4) * 32, Math.floor(61 / 4) * 32);
  }

  // 62: lock_closed (Closed brass padlock for locked hidden milestones in MilestonesUI)
  cell(62, (t) => {
    // Steel U-shackle closed into lock body
    t.rect(10, 6, 12, 2, hex("#c8d4e6"));
    t.rect(11, 5, 10, 1, hex("#e2eaf5"));
    t.rect(9, 7, 3, 8, hex("#9aa8be"));
    t.rect(10, 7, 1, 8, hex("#dce5f2"));
    t.rect(20, 7, 3, 8, hex("#9aa8be"));
    t.rect(21, 7, 1, 8, hex("#dce5f2"));
    // Brass padlock body with bevel & dark bronze outline
    t.rect(7, 14, 18, 13, hex("#4a3010"));
    t.rect(8, 15, 16, 11, hex("#c9972c"));
    t.rect(9, 16, 14, 9, hex("#e8b83a"));
    t.rect(10, 16, 12, 2, hex("#ffe07a"));
    // Keyhole
    t.rect(14, 18, 4, 3, hex("#3a220a"));
    t.rect(15, 21, 2, 3, hex("#3a220a"));
  });

  return sheet;
}

// ---------------------------------------------------------------------------
// 4. Species Eggs Sheet (128x1024 -> 4 cols x 32 rows of 32x32)
//    Rows 0..5   = gryphon, wyvern, moonkin, whelpling, murloc, mystery
//    Rows 6..11  = ram, clockwork, wolf, raptor, duskbat, galestrider
//    Rows 12..15 = gnoll, corehound, onyxian, firelord
//    Row 16      = pug (Perky Pug — Social Companion)
// ---------------------------------------------------------------------------

function buildEggs() {
  const sheet = new Canvas(128, 1024);
  const OUTLINE = hex("#1b1626");

  const eggSpecs = [
    { base: "#f5e3ba", shade: "#cfa86b", spot: "#8f5927", hi: "#fff7e0" }, // 0: gryphon
    { base: "#e8b46b", shade: "#b87433", spot: "#a62b2b", hi: "#ffe3ad" }, // 1: wyvern
    { base: "#4d5999", shade: "#2f386e", spot: "#8ce8ff", hi: "#8292db" }, // 2: moonkin
    { base: "#c43737", shade: "#7d1b1b", spot: "#ff9b38", hi: "#f06959" }, // 3: whelpling
    { base: "#4dc4b0", shade: "#2a857b", spot: "#ff7a6b", hi: "#9ef2e0" }, // 4: murloc
    { base: "#7342b8", shade: "#47247d", spot: "#ffd84d", hi: "#b380f2", mystery: true }, // 5: mystery
    { base: "#f0ece4", shade: "#b8b0a2", spot: "#d4a259", hi: "#ffffff" }, // 6: ram (Snow Ram)
    { base: "#d49b3b", shade: "#8f5e1e", spot: "#5ce6ff", hi: "#f5d78e" }, // 7: clockwork (Clockwork Squirrel)
    { base: "#7d8ba3", shade: "#4a566b", spot: "#e6f0ff", hi: "#b5c4db" }, // 8: wolf (Frostwolf Pup)
    { base: "#33a87b", shade: "#1c6b54", spot: "#e64833", hi: "#78deb2" }, // 9: raptor (Raptor Hatchling)
    { base: "#5e4b7a", shade: "#38294d", spot: "#f5b842", hi: "#947db5" }, // 10: duskbat (Duskbat)
    { base: "#4da6e8", shade: "#2568a8", spot: "#ffd859", hi: "#a8e0ff" }, // 11: galestrider (Galestrider Chick)
    { base: "#c98c3e", shade: "#7d4f1d", spot: "#4a2c16", hi: "#f0c878" }, // 12: gnoll (Mini Gnoll Pup — Hogger)
    { base: "#36252a", shade: "#1f1418", spot: "#ff6a1a", hi: "#6e464d" }, // 13: corehound (Core Hound Pup — Magmadar/Beast)
    { base: "#282236", shade: "#161221", spot: "#a654ff", hi: "#554773" }, // 14: onyxian (Onyxian Whelpling — Onyxia)
    { base: "#ff6b1a", shade: "#a8240a", spot: "#fff275", hi: "#ffb84d" }, // 15: firelord (Lil' Firelord — Ragnaros)
    { base: "#e6c79c", shade: "#b58d5e", spot: "#c93636", hi: "#faebd2", collar: true }, // 16: pug (Perky Pug)
  ];

  for (let row = 0; row < eggSpecs.length; row++) {
    const spec = eggSpecs[row];
    for (let frame = 0; frame < 4; frame++) {
      const t = new Canvas(32, 32);
      const tilt = frame === 1 ? -1 : (frame === 2 ? 1 : 0);
      const bounce = frame === 3 ? -1 : 0;

      // Shadow
      t.ellipse(16, 27, 8, 2, [20, 16, 30, 90]);

      // Egg shape
      for (let y = 7; y <= 26; y++) {
        const ny = (y - 17) / 10;
        const rx = 8.5 * (1 + ny * 0.22);
        const cx = 16 + tilt * (1 - ny * 0.5);
        for (let x = 5; x <= 27; x++) {
          const nx = (x - cx) / rx;
          if (nx * nx + ny * ny <= 1.0) {
            const col = (nx > 0.35 || ny > 0.45) ? hex(spec.shade) : (nx < -0.35 && ny < -0.2 ? hex(spec.hi) : hex(spec.base));
            t.set(x, y + bounce, ...col);
          }
        }
      }

      // Pattern spots, pug collar band, or mystery ?
      if (spec.mystery) {
        const q = hex(spec.spot);
        t.rect(14 + tilt, 12 + bounce, 5, 2, q);
        t.rect(17 + tilt, 14 + bounce, 2, 2, q);
        t.rect(15 + tilt, 16 + bounce, 3, 2, q);
        t.rect(15 + tilt, 20 + bounce, 2, 2, q);
      } else if (spec.collar) {
        // Perky Pug red collar band wrapped around the egg + gleaming gold ID tag!
        t.rect(8 + tilt, 17 + bounce, 16, 2, hex("#c93636"));
        t.rect(8 + tilt, 19 + bounce, 16, 1, hex("#8f1f1f"));
        t.rect(15 + tilt, 19 + bounce, 2, 3, hex("#ffd24d"));
        t.set(15 + tilt, 19 + bounce, ...hex("#fff5b8"));
      } else {
        t.ellipse(13 + tilt, 14 + bounce, 2, 2, hex(spec.spot));
        t.ellipse(19 + tilt, 19 + bounce, 2, 2, hex(spec.spot));
        t.rect(12 + tilt, 21 + bounce, 2, 2, hex(spec.spot));
      }

      // Frame 3: glowing hatch sparkles!
      if (frame === 3) {
        t.rect(6, 9, 2, 2, hex("#fff5a8"));
        t.rect(24, 11, 2, 2, hex("#fff5a8"));
      }

      t.outline(OUTLINE);
      sheet.blit(t, frame * 32, row * 32);
    }
  }

  return sheet;
}

// ---------------------------------------------------------------------------
// 5. Species Animated Sprite Sheets (256x256 -> 8 cols x 8 rows of 32x32)
//    Cols 0..3 = Baby (4 frames), Cols 4..7 = Adult (4 frames)
//    Rows: 0=idle, 1=happy, 2=eat, 3=sleep, 4=scared, 5=grumpy, 6=walk, 7=emote
// ---------------------------------------------------------------------------

const SPECIES_PALETTES = {
  gryphon: {
    body: "#d99b43", shade: "#9e6622", belly: "#f7ecd5",
    wing: "#8f5624", crest: "#f5c85b", beak: "#f5a623", eye: "#1b1626",
    style: "gryphon", winged: true,
  },
  wyvern: {
    body: "#c97b36", shade: "#8c4b19", belly: "#f2d6a7",
    wing: "#a33329", crest: "#6e2922", beak: "#f2e6cf", eye: "#1b1626",
    style: "wyvern", winged: true,
  },
  moonkin: {
    body: "#6d5b8c", shade: "#463861", belly: "#d9cfe8",
    wing: "#524373", crest: "#c99a49", beak: "#f2b84b", eye: "#ffe866",
    style: "moonkin", winged: true,
  },
  whelpling: {
    body: "#d13b3b", shade: "#8c1d24", belly: "#f5c26b",
    wing: "#a3222b", crest: "#ff9b38", beak: "#ffd866", eye: "#fff266",
    style: "whelpling", winged: true,
  },
  murloc: {
    body: "#3db89e", shade: "#1f7d70", belly: "#b5f2df",
    wing: "#ff7059", crest: "#ff8c59", beak: "#ffd866", eye: "#fff7cc",
    style: "murloc", winged: false,
  },
  ram: {
    body: "#f2efe9", shade: "#b8b0a2", belly: "#ffffff",
    wing: "#d9d2c7", crest: "#d4a259", beak: "#524a42", eye: "#1b1626",
    style: "ram", winged: false,
  },
  clockwork: {
    body: "#d49b3b", shade: "#8f5e1e", belly: "#f2d58a",
    wing: "#b5742a", crest: "#ffd859", beak: "#7a4e18", eye: "#5ce6ff",
    style: "clockwork", winged: false,
  },
  wolf: {
    body: "#7d8ba3", shade: "#4a566b", belly: "#e6edf5",
    wing: "#63728c", crest: "#d9e4f2", beak: "#2a2f3b", eye: "#ffd15c",
    style: "wolf", winged: false,
  },
  raptor: {
    body: "#33a87b", shade: "#1c6b54", belly: "#d9f2a7",
    wing: "#268562", crest: "#e64833", beak: "#ffd24a", eye: "#ffe859",
    style: "raptor", winged: false,
  },
  duskbat: {
    body: "#5e4b7a", shade: "#38294d", belly: "#9e8bb8",
    wing: "#453461", crest: "#b58ee6", beak: "#e8dff5", eye: "#ffb84d",
    style: "duskbat", winged: true,
  },
  galestrider: {
    body: "#4da6e8", shade: "#2568a8", belly: "#e8f7ff",
    wing: "#7ad4ff", crest: "#ffd859", beak: "#f5b833", eye: "#1b1626",
    style: "galestrider", winged: true,
  },
  // Unlockable Boss-Defeat Prestige Species (#339)
  gnoll: {
    body: "#c98c3e", shade: "#7d4f1d", belly: "#f2dcb3",
    wing: "#9e6628", crest: "#4a2c16", beak: "#362216", eye: "#ffd15c",
    style: "wolf", winged: false,
  },
  corehound: {
    body: "#36252a", shade: "#1f1418", belly: "#ff9e33",
    wing: "#542a22", crest: "#ff6a1a", beak: "#24161a", eye: "#fff275",
    style: "wolf", winged: false,
  },
  onyxian: {
    body: "#282236", shade: "#161221", belly: "#6e4d94",
    wing: "#6e32a8", crest: "#b870ff", beak: "#ffd84d", eye: "#ffe866",
    style: "whelpling", winged: true,
  },
  firelord: {
    body: "#ff6b1a", shade: "#b8280b", belly: "#fff275",
    wing: "#3a353d", crest: "#ffd233", beak: "#ff3b14", eye: "#ffffff",
    style: "firelord", winged: false,
  },
  // Unlockable Social Companion Species (#440 / #309)
  pug: {
    body: "#e6c79c", shade: "#b89062", belly: "#f7e8ce",
    wing: "#332624", crest: "#c93636", beak: "#ffd24d", eye: "#1b1626",
    style: "pug", winged: false,
  },
};

// Helper: pointed scalloped bat/dragon/wyvern wing (dir = -1 left, +1 right)
function drawBatWing(t, x, y, dir, isAdult, col, ribCol) {
  const rawSpan = isAdult ? 8 : 6;
  const maxSpan = dir > 0 ? Math.max(4, 29 - x) : Math.max(4, x - 2);
  const span = Math.min(rawSpan, maxSpan);
  const peakY = Math.max(2, y - (isAdult ? 5 : 4));
  const tipX = x + dir * span;
  // Upper leading wing-bone rising to sharp claw tip
  t.line(x, y, tipX, peakY, ribCol);
  t.line(x, y + 1, tipX, peakY + 1, col);
  // Membrane triangle + scalloped trailing fingers
  for (let s = 1; s <= span; s++) {
    const px = x + dir * s;
    const topY = Math.round(y + ((peakY - y) * s) / span);
    const botY = y + (isAdult ? 4 : 3) - Math.floor((s % 3) === 0 ? 2 : 0) - Math.floor((s * 2) / span);
    for (let py = topY; py <= botY; py++) {
      t.set(px, py, ...col);
    }
  }
  // Sharp wing-thumb claw spur at peak
  t.set(tipX, peakY - 1, ...ribCol);
}

// Helper: layered feathered avian wing (Gryphon, Moonkin, Galestrider)
function drawFeatherWing(t, x, y, dir, isAdult, col, hiCol) {
  const w = isAdult ? 7 : 5;
  t.ellipse(x + dir * Math.floor(w * 0.5), y, Math.ceil(w * 0.6), isAdult ? 4 : 3, col);
  // Tiered primary feather tips fanning outward
  for (let f = 0; f < 3; f++) {
    const fx = x + dir * (w - f);
    const fy = y - 1 + f * 2;
    t.rect(dir > 0 ? fx - 1 : fx - 1, fy, 3, 2, f === 0 ? hiCol : col);
  }
}

// Helper: 2px-thick pixel-stepped segment (avoids jagged 1px Bresenham sticks after outline pass)
function drawTailDot(t, x, y, topCol, botCol) {
  t.set(x, y, ...topCol);
  if (botCol) t.set(x, y + 1, ...botCol);
}

// Helper: cohesive species-specific tail for front-facing & dance poses (#405)
function drawFrontTail(t, pal, cx, baseY, wag, opts) {
  const style = pal.style;
  const dir = (opts && opts.dir) || 1;
  const isDance = !!(opts && opts.dance);
  const frame = (opts && opts.frame) || 0;
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const WHITE = hex("#ffffff");
  const STINGER = hex("#2b141a");
  const px = (dx) => cx + dir * dx;

  if (style === "wyvern") {
    // Cohesive 2px-thick curved scorpion tail arching up behind the shoulder
    drawTailDot(t, px(5), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(6), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(7), baseY + 3, BODY, SHADE);
    drawTailDot(t, px(8), baseY + 2 + wag, BODY, SHADE);
    drawTailDot(t, px(9), baseY + 1 + wag, BODY, SHADE);
    // Ascending curve (2px wide)
    t.set(px(10), baseY + wag, ...BODY); t.set(px(9), baseY + wag, ...SHADE);
    t.set(px(11), baseY - 1 + wag, ...BODY); t.set(px(10), baseY - 1 + wag, ...SHADE);
    t.set(px(11), baseY - 2 + wag, ...BODY); t.set(px(10), baseY - 2 + wag, ...SHADE);
    t.set(px(11), baseY - 3 + wag, ...BODY); t.set(px(10), baseY - 3 + wag, ...SHADE);
    t.set(px(11), baseY - 4 + wag, ...BODY); t.set(px(10), baseY - 4 + wag, ...SHADE);
    // Upper hook curling inward into maroon barb + dark stinger point
    drawTailDot(t, px(10), baseY - 6 + wag, BODY, SHADE);
    drawTailDot(t, px(9), baseY - 7 + wag, BODY, CREST);
    drawTailDot(t, px(8), baseY - 7 + wag, CREST, CREST);
    t.set(px(7), baseY - 7 + wag, ...CREST);
    t.set(px(7), baseY - 6 + wag, ...STINGER);
    t.set(px(6), baseY - 6 + wag, ...STINGER);
  } else if (style === "whelpling") {
    // Sweeping 2px-thick dragon tail with a crisp diamond spade tip
    drawTailDot(t, px(5), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(6), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(7), baseY + 3, BODY, SHADE);
    drawTailDot(t, px(8), baseY + 3 + wag, BODY, SHADE);
    drawTailDot(t, px(9), baseY + 2 + wag, BODY, SHADE);
    // Diamond spade tip (not a boxy 3x3 square)
    const sx = px(11);
    const sy = baseY + 2 + wag;
    t.set(sx, sy - 1, ...CREST);
    t.set(sx - dir, sy, ...CREST);
    t.set(sx, sy, ...BEAK);
    t.set(sx + dir, sy, ...CREST);
    t.set(sx, sy + 1, ...CREST);
  } else if (style === "raptor") {
    // Long, sleek tapered 2px->1px striped counterbalancing raptor tail (no spade)
    drawTailDot(t, px(4), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(5), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(6), baseY + 3, CREST, SHADE);
    drawTailDot(t, px(7), baseY + 3, BODY, SHADE);
    drawTailDot(t, px(8), baseY + 2 + wag, BODY, SHADE);
    drawTailDot(t, px(9), baseY + 2 + wag, CREST, SHADE);
    t.set(px(10), baseY + 1 + wag, ...BODY);
    t.set(px(11), baseY + 1 + wag, ...SHADE);
  } else if (style === "gryphon") {
    // Curved 2px-thick tawny lion tail with sculpted dark-brown teardrop tuft (WING/SHADE, not bright CREST)
    drawTailDot(t, px(5), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(6), baseY + 4, BODY, SHADE);
    drawTailDot(t, px(7), baseY + 3, BODY, SHADE);
    drawTailDot(t, px(8), baseY + 2 + wag, BODY, SHADE);
    drawTailDot(t, px(9), baseY + 1 + wag, BODY, SHADE);
    // Dark-brown lion tuft (teardrop shape)
    t.set(px(10), baseY + wag, ...WING);
    t.set(px(10), baseY + 1 + wag, ...WING);
    t.set(px(10), baseY + 2 + wag, ...SHADE);
    t.set(px(11), baseY + wag, ...WING);
    t.set(px(11), baseY + 1 + wag, ...WING);
    t.set(px(12), baseY + wag, ...SHADE);
  } else if (style === "galestrider") {
    // Twin flowing golden-tipped sky-ribbon tail feathers
    if (isDance) {
      const ribbon = hex("#9be7ff");
      t.line(cx - 11, baseY + 4 - (frame % 2) * 2, cx + 11, baseY + 1 + (frame % 2) * 2, ribbon);
      t.line(cx - 10, baseY - 1 + (frame % 2) * 2, cx + 10, baseY - 3 - (frame % 2) * 2, WHITE);
    }
    // Upper sky-ribbon feather
    drawTailDot(t, px(5), baseY + 3, WING, BODY);
    drawTailDot(t, px(6), baseY + 3, WING, BODY);
    drawTailDot(t, px(7), baseY + 2, WING, BODY);
    drawTailDot(t, px(8), baseY + 2 + wag, WING, BODY);
    t.set(px(9), baseY + 1 + wag, ...WING);
    t.set(px(10), baseY + 1 + wag, ...CREST);
    t.set(px(11), baseY + wag, ...CREST);
    // Lower sky-ribbon feather
    drawTailDot(t, px(5), baseY + 5, BODY, SHADE);
    drawTailDot(t, px(6), baseY + 5, BODY, SHADE);
    drawTailDot(t, px(7), baseY + 5 - wag, BODY, SHADE);
    t.set(px(8), baseY + 5 - wag, ...WING);
    t.set(px(9), baseY + 5 - wag, ...CREST);
    t.set(px(10), baseY + 6 - wag, ...CREST);
  } else if (style === "wolf") {
    // Big bushy plumed tail curling up behind (Frostwolf / Gnoll / Corehound)
    t.ellipse(px(9), baseY + 1 + wag, 3.5, 5, SHADE);
    t.ellipse(px(9), baseY + wag, 2.5, 3.5, BODY);
    t.ellipse(px(10), baseY - 2 + wag, 2, 2.5, CREST);
  } else if (style === "clockwork") {
    // Graceful curled S-curve mechanical squirrel tail arching up & over behind right side
    t.ellipse(px(7), baseY + 2 + wag, 3, 3.5, SHADE);
    t.ellipse(px(9), baseY - 2 + wag, 3.2, 4, BODY);
    t.ellipse(px(8), baseY - 6 + wag, 3.2, 3, BODY);
    t.ellipse(px(7), baseY - 6 + wag, 1.8, 1.8, BELLY); // curled brass spiral tip
    t.set(px(9), baseY - 2 + wag, ...SHADE); // tiny gear axle rivet on tail
    if (isDance) {
      // Spinning wind-up key toggling vertical/horizontal
      if (frame % 2 === 0) {
        t.rect(cx - 11, baseY - 1, 4, 2, CREST);
        t.rect(cx - 12, baseY - 3, 2, 6, CREST);
      } else {
        t.rect(cx - 11, baseY - 1, 4, 2, CREST);
        t.rect(cx - 12, baseY - 1, 2, 2, WHITE);
      }
    } else {
      // Compact curved brass wind-up key loop tucked at left hip
      t.rect(cx - 8, baseY + 1, 3, 2, SHADE);
      t.ellipse(cx - 10, baseY + 2, 2.2, 2.8, CREST);
      t.set(cx - 10, baseY + 2, ...SHADE); // key bow cutout
    }
  } else if (style === "ram") {
    t.ellipse(px(8), baseY + 3 + (isDance ? (frame % 2) : 0), 2, 2, BELLY);
  } else if (style === "pug") {
    // Tightly curled cinnamon-roll pug tail peeking out & wagging!
    const w = isDance ? ((frame % 2 === 0) ? -1 : 1) : wag;
    t.ellipse(px(8), baseY + 1 + w, 2.8, 2.8, SHADE);
    t.ellipse(px(8), baseY + w, 2.1, 2.1, BODY);
    t.set(px(8), baseY + w, ...SHADE);
  }
}

// Helper: cohesive species-specific tail trailing left in right-facing side-profile poses (#405)
// mode: "walk" | "work" | "sit" | "fly"
function drawSideTail(t, pal, isAdult, cx, baseY, wag, mode) {
  const style = pal.style;
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const STINGER = hex("#2b141a");

  if (style === "wyvern") {
    if (mode === "sit") {
      // Relaxed curled scorpion tail resting low behind with upturned stinger
      drawTailDot(t, cx - 5, baseY + 4, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 4, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 4, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY + 4, BODY, SHADE);
      drawTailDot(t, cx - 9, baseY + 3, BODY, SHADE);
      t.set(cx - 10, baseY + 2, ...BODY); t.set(cx - 9, baseY + 2, ...CREST);
      t.set(cx - 9, baseY + 1, ...CREST);
      t.set(cx - 8, baseY + 1, ...STINGER);
    } else if (mode === "fly") {
      // Swept-back horizontal scorpion tail hooking up into stinger barb
      drawTailDot(t, cx - 5, baseY + 1, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 1, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 1 + wag, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY + 1 + wag, BODY, SHADE);
      drawTailDot(t, cx - 9, baseY + wag, BODY, SHADE);
      drawTailDot(t, cx - 10, baseY - 1 + wag, BODY, CREST);
      t.set(cx - 9, baseY - 2 + wag, ...CREST);
      t.set(cx - 8, baseY - 2 + wag, ...STINGER);
    } else {
      // Walk / work: cohesive 2px-thick curved scorpion tail arching up behind
      drawTailDot(t, cx - 5, baseY + 3, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 3, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 2, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY + 1 + wag, BODY, SHADE);
      drawTailDot(t, cx - 9, baseY + wag, BODY, SHADE);
      // Ascending arch (2px wide)
      t.set(cx - 10, baseY - 1 + wag, ...BODY); t.set(cx - 9, baseY - 1 + wag, ...SHADE);
      t.set(cx - 10, baseY - 2 + wag, ...BODY); t.set(cx - 9, baseY - 2 + wag, ...SHADE);
      t.set(cx - 10, baseY - 3 + wag, ...BODY); t.set(cx - 9, baseY - 3 + wag, ...SHADE);
      t.set(cx - 10, baseY - 4 + wag, ...BODY); t.set(cx - 9, baseY - 4 + wag, ...SHADE);
      // Upper hook & stinger barb
      drawTailDot(t, cx - 9, baseY - 6 + wag, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY - 7 + wag, BODY, CREST);
      drawTailDot(t, cx - 7, baseY - 7 + wag, CREST, CREST);
      t.set(cx - 6, baseY - 6 + wag, ...STINGER);
      t.set(cx - 5, baseY - 6 + wag, ...STINGER);
    }
  } else if (style === "whelpling") {
    const sy = mode === "sit" ? baseY + 4 : (mode === "fly" ? baseY + 1 : baseY + 3);
    const tipY = mode === "sit" ? baseY + 4 : (mode === "fly" ? baseY + wag : baseY + 1 + wag);
    const midY = Math.round((sy + tipY) * 0.5);
    drawTailDot(t, cx - 5, sy, BODY, SHADE);
    drawTailDot(t, cx - 6, sy, BODY, SHADE);
    drawTailDot(t, cx - 7, midY, BODY, SHADE);
    drawTailDot(t, cx - 8, tipY, BODY, SHADE);
    drawTailDot(t, cx - 9, tipY, BODY, SHADE);
    // Connected arrowhead/spade tip (solid bridge into shaft, never reads as a detached + sparkle)
    const sx = cx - 10;
    t.set(sx + 1, tipY - 1, ...CREST);
    t.set(sx, tipY - 1, ...CREST);
    t.set(sx + 1, tipY, ...CREST);
    t.set(sx, tipY, ...BEAK);
    t.set(sx - 1, tipY, ...CREST);
    t.set(sx, tipY + 1, ...CREST);
    t.set(sx + 1, tipY + 1, ...CREST);
  } else if (style === "raptor") {
    // Sleek tapered 2px->1px striped raptor tail (NO dragon spade)
    const sy = mode === "sit" ? baseY + 4 : (mode === "fly" ? baseY + 1 : baseY + 3);
    const tipY = mode === "sit" ? baseY + 5 : (mode === "fly" ? baseY + wag : baseY + 1 + wag);
    const midY = Math.round((sy + tipY) * 0.5);
    drawTailDot(t, cx - 5, sy, BODY, SHADE);
    drawTailDot(t, cx - 6, sy, CREST, SHADE);
    drawTailDot(t, cx - 7, midY, BODY, SHADE);
    drawTailDot(t, cx - 8, midY, BODY, SHADE);
    drawTailDot(t, cx - 9, tipY, CREST, SHADE);
    t.set(cx - 10, tipY, ...BODY);
    t.set(cx - 11, tipY, ...SHADE);
  } else if (style === "gryphon") {
    // Curved tawny lion tail with dark-brown teardrop tuft (WING/SHADE, never yellow CREST)
    if (mode === "sit") {
      drawTailDot(t, cx - 5, baseY + 4, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 5, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 5, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY + 5, BODY, SHADE);
      t.set(cx - 9, baseY + 4, ...WING);
      t.set(cx - 9, baseY + 5, ...WING);
      t.set(cx - 10, baseY + 4, ...WING);
      t.set(cx - 10, baseY + 5, ...SHADE);
      t.set(cx - 11, baseY + 5, ...SHADE);
    } else if (mode === "fly") {
      drawTailDot(t, cx - 5, baseY + 1, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 1, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 1 + wag, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY + 1 + wag, BODY, SHADE);
      t.set(cx - 9, baseY + wag, ...WING);
      t.set(cx - 9, baseY + 1 + wag, ...WING);
      t.set(cx - 10, baseY + wag, ...WING);
      t.set(cx - 10, baseY + 1 + wag, ...SHADE);
      t.set(cx - 11, baseY + 1 + wag, ...SHADE);
    } else {
      drawTailDot(t, cx - 5, baseY + 3, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 3, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 2, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY + 1 + wag, BODY, SHADE);
      // Dark-brown lion tuft curling gently up-left
      t.set(cx - 9, baseY + wag, ...WING);
      t.set(cx - 9, baseY + 1 + wag, ...WING);
      t.set(cx - 9, baseY + 2 + wag, ...SHADE);
      t.set(cx - 10, baseY + wag, ...WING);
      t.set(cx - 10, baseY + 1 + wag, ...WING);
      t.set(cx - 11, baseY + wag, ...SHADE);
    }
  } else if (style === "galestrider") {
    if (mode === "fly") {
      // 3-feather fanned sky-ribbon tail plumes sweeping back
      drawTailDot(t, cx - 5, baseY - 1, WING, BODY);
      drawTailDot(t, cx - 7, baseY - 2 + wag, WING, BODY);
      t.set(cx - 9, baseY - 3 + wag, ...WING);
      t.set(cx - 10, baseY - 3 + wag, ...CREST);
      drawTailDot(t, cx - 5, baseY + 1, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 1 + wag, WING, BODY);
      t.set(cx - 9, baseY + 1 + wag, ...WING);
      t.set(cx - 10, baseY + 1 + wag, ...CREST);
      drawTailDot(t, cx - 6, baseY + 2, BODY, SHADE);
      t.set(cx - 8, baseY + 3 + wag, ...BODY);
      t.set(cx - 9, baseY + 3 + wag, ...CREST);
    } else if (mode === "sit") {
      // Twin sky-ribbon feathers resting smoothly behind (continuous cyan-blue plumes with gold tips)
      drawTailDot(t, cx - 5, baseY + 3, WING, BODY);
      drawTailDot(t, cx - 6, baseY + 3, WING, BODY);
      drawTailDot(t, cx - 7, baseY + 3, WING, BODY);
      drawTailDot(t, cx - 8, baseY + 3, WING, BODY);
      t.set(cx - 9, baseY + 3, ...WING);
      t.set(cx - 10, baseY + 3, ...CREST);
      drawTailDot(t, cx - 5, baseY + 5, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 5, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 5, BODY, SHADE);
      t.set(cx - 8, baseY + 5, ...WING);
      t.set(cx - 9, baseY + 5, ...CREST);
    } else {
      // Walk / work: twin flowing golden-tipped sky-ribbon feathers trailing left
      drawTailDot(t, cx - 5, baseY + 2, WING, BODY);
      drawTailDot(t, cx - 6, baseY + 2, WING, BODY);
      drawTailDot(t, cx - 7, baseY + 1 + wag, WING, BODY);
      drawTailDot(t, cx - 8, baseY + 1 + wag, WING, BODY);
      t.set(cx - 9, baseY + wag, ...WING);
      t.set(cx - 10, baseY + wag, ...CREST);
      // Lower ribbon feather
      drawTailDot(t, cx - 5, baseY + 4, BODY, SHADE);
      drawTailDot(t, cx - 6, baseY + 4, BODY, SHADE);
      drawTailDot(t, cx - 7, baseY + 4 - wag, BODY, SHADE);
      drawTailDot(t, cx - 8, baseY + 4 - wag, WING, BODY);
      t.set(cx - 9, baseY + 5 - wag, ...CREST);
    }
  } else if (style === "wolf") {
    // Bushy plumed tail (Frostwolf / Gnoll / Corehound) with full 3-tone shading
    if (mode === "sit") {
      t.ellipse(cx - 8, baseY + 3, 3.2, 3.0, SHADE);
      t.ellipse(cx - 8, baseY + 2, 2.2, 2.2, BODY);
      t.ellipse(cx - 9, baseY + 1, 1.6, 1.8, CREST);
    } else if (mode === "fly") {
      t.ellipse(cx - 8, baseY + 1 + wag, 3.5, 2.5, SHADE);
      t.ellipse(cx - 8, baseY + wag, 2.5, 1.8, BODY);
      t.ellipse(cx - 10, baseY + wag, 1.8, 1.6, CREST);
    } else {
      t.ellipse(cx - 8, baseY + 1 + wag, 3.2, 4.2, SHADE);
      t.ellipse(cx - 8, baseY + wag, 2.2, 3.0, BODY);
      t.ellipse(cx - 9, baseY - 2 + wag, 1.8, 2.0, CREST);
    }
  } else if (style === "clockwork") {
    // Curled S-curve brass squirrel tail matching front view
    const ty = mode === "sit" ? baseY + 2 : (mode === "fly" ? baseY : baseY + 1 + wag);
    t.ellipse(cx - 6, ty + 1, 2.6, 3.0, SHADE);
    t.ellipse(cx - 8, ty - 2, 2.8, 3.4, BODY);
    t.ellipse(cx - 7, ty - 5, 2.6, 2.4, BODY);
    t.ellipse(cx - 6, ty - 5, 1.4, 1.4, BELLY);
    t.set(cx - 8, ty - 2, ...SHADE);
  } else if (style === "moonkin" || style === "ram") {
    const ty = mode === "sit" ? baseY + 4 : (mode === "fly" ? baseY + 1 + wag : baseY + 3);
    t.ellipse(cx - 7, ty, 3, 2, style === "ram" ? BELLY : WING);
  } else if (style === "pug") {
    // Tight spiral curly pug tail perched over the rump
    const ty = mode === "sit" ? baseY + 2 : (mode === "fly" ? baseY - 1 + wag : baseY + wag);
    t.ellipse(cx - 7, ty, 2.8, 2.8, SHADE);
    t.ellipse(cx - 7, ty - 1, 2.1, 2.1, BODY);
    t.set(cx - 7, ty - 1, ...SHADE);
  } else if (style === "murloc") {
    if (mode === "fly") {
      t.rect(cx - 10, baseY + 1 + wag, 4, 2, SHADE);
      t.rect(cx - 9, baseY + 3 - wag, 4, 2, SHADE);
      for (let s = 0; s < (isAdult ? 4 : 3); s++) {
        t.rect(cx - 5 + s * 3, baseY - 5, 2, 3, WING);
      }
    } else {
      const topY = mode === "sit" ? baseY - 2 : baseY - 4;
      const spineCount = isAdult ? 4 : 3;
      for (let s = 0; s < spineCount; s++) {
        t.rect(cx - 7 + s, topY + s * 2, 3, 2, WING);
      }
    }
  }
}

// Helper: cohesive species-specific tail seen from behind in idle_back (#405)
function drawBackTail(t, pal, cx, baseY, tailWag) {
  const style = pal.style;
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const STINGER = hex("#2b141a");

  if (style === "wolf") {
    // Bushy plumed tail centered on the back
    t.ellipse(cx + tailWag, baseY + 5, 3.4, 4.0, SHADE);
    t.ellipse(cx + tailWag, baseY + 4, 2.4, 2.8, BODY);
    t.ellipse(cx + tailWag, baseY + 2, 1.8, 1.8, CREST);
  } else if (style === "clockwork") {
    // Curled brass squirrel tail rising from the lower back
    t.ellipse(cx + tailWag, baseY + 5, 3.0, 3.2, SHADE);
    t.ellipse(cx + tailWag, baseY + 2, 3.2, 3.2, BODY);
    t.ellipse(cx + tailWag, baseY + 1, 1.8, 1.8, BELLY);
    t.set(cx + tailWag, baseY + 4, ...SHADE);
  } else if (style === "ram") {
    t.ellipse(cx + tailWag, baseY + 6, 2.4, 2.2, BELLY);
  } else if (style === "pug") {
    // Cute tight curly pug tail centered on the rump
    t.ellipse(cx + tailWag, baseY + 4, 2.8, 2.6, SHADE);
    t.ellipse(cx + tailWag, baseY + 3, 2.0, 2.0, BODY);
    t.set(cx + tailWag, baseY + 3, ...SHADE);
  } else if (style === "moonkin") {
    t.ellipse(cx + tailWag, baseY + 6, 3.0, 2.0, WING);
  } else if (style === "gryphon") {
    // Curved tawny lion tail sweeping down & slightly aside with dark-brown WING tuft
    t.rect(cx - 1, baseY + 4, 2, 2, BODY);
    t.rect(cx - 1 + tailWag, baseY + 5, 2, 2, SHADE);
    t.rect(cx + tailWag, baseY + 6, 2, 2, BODY);
    // Dark-brown lion tuft
    const tx = cx + 1 + tailWag * 2;
    t.rect(tx - 1, baseY + 7, 3, 2, WING);
    t.set(tx, baseY + 9, ...SHADE);
  } else if (style === "wyvern") {
    // Iconic arched scorpion tail curving up from behind!
    t.rect(cx - 1, baseY + 4, 2, 2, SHADE);
    t.rect(cx + 1 + tailWag, baseY + 3, 2, 2, BODY);
    t.rect(cx + 2 + tailWag, baseY + 1, 2, 3, BODY);
    t.rect(cx + 2 + tailWag, baseY - 2, 2, 3, SHADE);
    t.rect(cx + 1 + tailWag, baseY - 4, 2, 2, BODY);
    t.rect(cx - 1 + tailWag, baseY - 5, 3, 2, CREST);
    t.set(cx - 1 + tailWag, baseY - 4, ...STINGER);
    t.set(cx - 2 + tailWag, baseY - 4, ...STINGER);
  } else if (style === "galestrider") {
    // Twin sky-ribbon tail feathers fanning from the lower back with golden CREST tips
    t.rect(cx - 3 + tailWag, baseY + 5, 2, 3, WING);
    t.set(cx - 4 + tailWag, baseY + 7, ...BODY);
    t.rect(cx - 4 + tailWag, baseY + 8, 2, 2, CREST);
    t.rect(cx + 1 + tailWag, baseY + 5, 2, 3, WING);
    t.set(cx + 3 + tailWag, baseY + 7, ...BODY);
    t.rect(cx + 2 + tailWag, baseY + 8, 2, 2, CREST);
  } else if (style === "raptor") {
    // Tapered striped raptor tail curving down & slightly right
    t.rect(cx - 1, baseY + 4, 2, 2, BODY);
    t.rect(cx - 1 + tailWag, baseY + 6, 2, 2, CREST);
    t.rect(cx + tailWag, baseY + 7, 2, 2, SHADE);
    t.set(cx + 1 + tailWag * 2, baseY + 8, ...BODY);
    t.set(cx + 1 + tailWag * 2, baseY + 9, ...CREST);
  } else if (style === "whelpling") {
    // Curved dragon tail with solid connected spade tip
    t.rect(cx - 1, baseY + 4, 2, 2, BODY);
    t.rect(cx - 1 + tailWag, baseY + 5, 2, 2, SHADE);
    const sx = cx + tailWag * 2;
    t.set(sx - 1, baseY + 7, ...CREST);
    t.set(sx, baseY + 7, ...BEAK);
    t.set(sx + 1, baseY + 7, ...CREST);
    t.set(sx - 1, baseY + 8, ...CREST);
    t.set(sx, baseY + 8, ...CREST);
    t.set(sx + 1, baseY + 8, ...CREST);
    t.set(sx, baseY + 9, ...CREST);
  }
}

function drawPetFrame(pal, isAdult, row, frame, opts) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const EYE = hex(pal.eye);
  const WHITE = hex("#ffffff");
  const BLUSH = hex("#ff8ca6", 180);
  const style = pal.style;

  // Per-row animation dynamics
  let bobY = 0;
  let shiftX = 0;
  let wingLift = 0;
  let legPhase = 0;
  let eyeShiftX = 0;

  if (row === 0) { // idle
    bobY = (frame === 1 || frame === 2) ? -1 : 0;
    wingLift = frame === 2 ? -1 : 0;
  } else if (row === 1) { // happy / celebrate
    bobY = (frame === 1 || frame === 3) ? -2 : (frame === 2 ? -3 : 0);
    wingLift = -2;
  } else if (row === 2) { // eat / drink
    bobY = (frame % 2 === 1) ? 1 : 0;
  } else if (row === 3) { // sleep
    bobY = 3 + (frame >= 2 ? 1 : 0);
  } else if (row === 4) { // scared
    shiftX = (frame % 2 === 0) ? -1 : 1;
    bobY = 1;
  } else if (row === 5) { // grumpy
    bobY = (frame === 2) ? 1 : 0;
  } else if (row === 6) { // walk
    bobY = (frame % 2 === 1) ? -2 : 0;
    legPhase = frame % 2 === 0 ? -1 : 1;
  } else if (row === 7) { // emote / dance / wave
    bobY = (frame === 1 || frame === 3) ? -2 : 0;
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    wingLift = (frame % 2 === 1) ? -2 : -1;
  } else if (row === 16) { // idle_look: neutral -> curious glance left -> glance right -> blink center
    if (frame === 1) {
      shiftX = -1;
      eyeShiftX = -1;
      wingLift = -1;
    } else if (frame === 2) {
      shiftX = 1;
      eyeShiftX = 1;
      wingLift = -1;
    }
  } else if (row === 17) { // idle_stretch: neutral -> big upward stretch & yawn -> cozy sigh -> neutral
    if (frame === 1) {
      bobY = -2;
      wingLift = -3;
    } else if (frame === 2) {
      bobY = -1;
      wingLift = -1;
    }
  } else if (row === 18) { // idle_fidget: neutral -> crouch anticipation -> playful mini-hop -> soft land
    if (frame === 1) {
      bobY = 1;
      wingLift = 1;
    } else if (frame === 2) {
      bobY = -3;
      wingLift = -3;
      legPhase = -1;
    }
  } else if (row === 19) { // idle_groom: neutral -> cozy preen left -> cozy preen right -> neutral
    if (frame === 1) {
      bobY = 1;
      shiftX = -1;
      wingLift = 1;
    } else if (frame === 2) {
      bobY = 1;
      shiftX = 1;
      wingLift = -1;
    }
  }

  const cx = 16 + shiftX;
  const baseY = (isAdult ? 19 : 20) + bobY;
  const wag = frame % 2;

  // Ground shadow (skipped when generating shadow-free Spirit forms)
  if (!opts || !opts.noShadow) {
    t.ellipse(16, 29, isAdult ? 9 : 7, 2, [20, 16, 30, 85]);
  }

  // 1. Species-specific Tail (back layer)
  drawFrontTail(t, pal, cx, baseY, wag);

  // 2. Species-specific Wings / Dorsal Fins (back layer)
  const wy = baseY + wingLift;
  if (style === "wyvern" || style === "whelpling" || style === "duskbat") {
    // Pointed leathery scalloped bat/dragon wings!
    const wSpan = style === "duskbat" ? true : isAdult;
    drawBatWing(t, cx - 5, wy, -1, wSpan, WING, style === "wyvern" ? CREST : SHADE);
    drawBatWing(t, cx + 5, wy, 1, wSpan, WING, style === "wyvern" ? CREST : SHADE);
  } else if (style === "gryphon" || style === "galestrider") {
    // Layered feathered raptor/wind-bird wings!
    drawFeatherWing(t, cx - 5, wy, -1, isAdult, WING, style === "galestrider" ? BELLY : CREST);
    drawFeatherWing(t, cx + 5, wy, 1, isAdult, WING, style === "galestrider" ? BELLY : CREST);
  } else if (style === "moonkin") {
    // Stubby owlbear feathered arms/wings
    t.ellipse(cx - 8, wy + 1, isAdult ? 4.5 : 3.5, isAdult ? 4 : 3, WING);
    t.ellipse(cx + 8, wy + 1, isAdult ? 4.5 : 3.5, isAdult ? 4 : 3, WING);
  }

  // 3. Species-specific Body Silhouette!
  let bodyRx = isAdult ? 7.5 : 6;
  let bodyRy = row === 3 ? (isAdult ? 5.5 : 4.5) : (isAdult ? 7 : 5.5);

  if (style === "murloc") {
    // Slim amphibious torso with little webbed side-arms
    bodyRx = isAdult ? 6 : 5;
    bodyRy = row === 3 ? 4.5 : (isAdult ? 6 : 5);
    t.ellipse(cx, baseY + 3, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 2, bodyRx - 0.6, bodyRy - 0.6, BODY);
    t.ellipse(cx, baseY + 3, bodyRx * 0.65, bodyRy * 0.62, BELLY);
    if (row !== 3) {
      // Little webbed frog arms out to sides
      t.rect(cx - bodyRx - 2, baseY + 1 + wag, 3, 2, BODY);
      t.rect(cx + bodyRx, baseY + 1 - wag, 3, 2, BODY);
      t.set(cx - bodyRx - 2, baseY + 3 + wag, ...WING);
      t.set(cx + bodyRx + 2, baseY + 3 - wag, ...WING);
    }
  } else if (style === "ram") {
    // Cloud-like scalloped fluffy wool fleece body!
    t.ellipse(cx, baseY + 2, isAdult ? 8 : 6.5, row === 3 ? 5 : (isAdult ? 6.5 : 5.5), SHADE);
    t.ellipse(cx - 3, baseY + 1, 4.5, 4, BODY);
    t.ellipse(cx + 3, baseY + 1, 4.5, 4, BODY);
    t.ellipse(cx, baseY + 3, 5.5, 4.5, BELLY);
    t.ellipse(cx, baseY - 1, 5, 3.5, BELLY);
  } else if (style === "clockwork") {
    // Rounded brass squirrel body with riveted chest plate, glowing cyan core & tucked front paws!
    bodyRx = isAdult ? 6.8 : 5.6;
    bodyRy = row === 3 ? 5 : (isAdult ? 6.5 : 5.5);
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
    t.ellipse(cx, baseY + 2, bodyRx * 0.62, bodyRy * 0.62, BELLY);
    // Tiny glowing cyan power core + tucked squirrel paws
    t.rect(cx - 1, baseY + 1, 2, 2, EYE);
    if (row !== 3) {
      t.rect(cx - 4, baseY + 1, 2, 2, SHADE);
      t.rect(cx + 2, baseY + 1, 2, 2, SHADE);
    }
  } else if (style === "moonkin") {
    // Plump pear-shaped owlbear body with feathery belly chevron tufts!
    bodyRx = isAdult ? 8.5 : 7;
    bodyRy = row === 3 ? 5.5 : (isAdult ? 7.5 : 6);
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
    t.ellipse(cx, baseY + 3, bodyRx * 0.68, bodyRy * 0.62, BELLY);
    // Owl feather chevrons on belly
    t.rect(cx - 3, baseY + 2, 2, 1, SHADE);
    t.rect(cx + 1, baseY + 2, 2, 1, SHADE);
    t.rect(cx - 1, baseY + 4, 2, 1, SHADE);
  } else if (style === "whelpling") {
    // Scaled crimson dragon body with horizontal golden belly plates!
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
    t.ellipse(cx, baseY + 3, bodyRx * 0.58, bodyRy * 0.62, BELLY);
    // Horizontal dragon belly plate ribs
    t.rect(cx - 3, baseY + 1, 6, 1, SHADE);
    t.rect(cx - 3, baseY + 3, 6, 1, SHADE);
    t.rect(cx - 2, baseY + 5, 4, 1, SHADE);
  } else if (style === "raptor") {
    // Slim athletic emerald theropod body with dark jungle stripes & tiny claws
    bodyRx = isAdult ? 6 : 5;
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.5, bodyRy - 0.5, BODY);
    t.ellipse(cx, baseY + 3, bodyRx * 0.55, bodyRy * 0.6, BELLY);
    // Jungle stripes on flanks
    t.rect(cx - bodyRx + 1, baseY, 2, 1, SHADE);
    t.rect(cx + bodyRx - 3, baseY, 2, 1, SHADE);
    if (row !== 3) {
      t.rect(cx - bodyRx - 1, baseY + 1, 2, 2, BODY);
      t.rect(cx + bodyRx - 1, baseY + 1, 2, 2, BODY);
    }
  } else if (style === "wolf") {
    // Sleek grey wolf body with jagged fluffy snow-white chest ruff!
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
    // Jagged fluffy chest mane/ruff
    t.ellipse(cx, baseY, bodyRx * 0.78, 3.5, BELLY);
    t.rect(cx - 3, baseY + 2, 2, 2, BELLY);
    t.rect(cx + 1, baseY + 2, 2, 2, BELLY);
    t.rect(cx - 1, baseY + 3, 2, 2, BELLY);
  } else if (style === "pug") {
    // Plump cozy fawn pug body with cream chest & iconic red collar + gold ID tag!
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
    t.ellipse(cx, baseY + 2, bodyRx * 0.62, bodyRy * 0.6, BELLY);
    if (row !== 3) {
      // Red collar band at neckline with gleaming gold tag
      const colW = isAdult ? 10 : 8;
      t.rect(cx - Math.floor(colW / 2), baseY - 2, colW, 2, CREST);
      t.rect(cx - 1, baseY, 2, 2, BEAK);
      t.set(cx - 1, baseY, ...hex("#fff5b8"));
    }
  } else if (style === "galestrider") {
    // Graceful slender sky-blue wind-bird torso with radiant white chest
    bodyRx = isAdult ? 6.5 : 5.5;
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.5, bodyRy - 0.5, BODY);
    t.ellipse(cx, baseY + 2, bodyRx * 0.62, bodyRy * 0.68, BELLY);
  } else {
    // Gryphon, Wyvern, Duskbat standard plump torso
    t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
    t.ellipse(cx, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
    t.ellipse(cx, baseY + 3, bodyRx * 0.62, bodyRy * 0.58, BELLY);
  }

  // 4. Species-specific Head & Iconic Silhouettes!
  const headY = row === 3 ? baseY : baseY - (isAdult ? 6 : 5);
  let headRx = isAdult ? 7 : 6;
  let headRy = isAdult ? 6 : 5;

  if (style === "wyvern") {
    // Fluffy crimson-brown LION MANE framing a feline cub face + rounded cat ears (no moth antennae!)
    const maneRx = isAdult ? 8.8 : 7.2;
    const maneRy = isAdult ? 7.2 : 5.8;
    t.ellipse(cx, headY, maneRx, maneRy, CREST);
    t.ellipse(cx - 5, headY - 3, 2.5, 2.5, CREST);
    t.ellipse(cx + 5, headY - 3, 2.5, 2.5, CREST);
    t.ellipse(cx, headY + 4, 5, 2.5, CREST);
    // Rounded feline ears poking through mane
    t.ellipse(cx - 5, headY - 6, 2.2, 2.2, BODY);
    t.ellipse(cx + 5, headY - 6, 2.2, 2.2, BODY);
    t.set(cx - 5, headY - 6, ...BELLY);
    t.set(cx + 5, headY - 6, ...BELLY);
    // Inner tawny lion face
    t.ellipse(cx, headY, isAdult ? 6 : 5, isAdult ? 5 : 4.5, BODY);
    t.ellipse(cx, headY + 2, 3.5, 2.2, BELLY);
  } else if (style === "murloc") {
    // Wide bulbous frog-fish head + flared coral cheek/gill frills + spiky dorsal mohawk!
    headRx = isAdult ? 8.5 : 7.5;
    headRy = isAdult ? 5.5 : 4.8;
    // Flared coral gill/cheek fins jutting left & right!
    t.rect(cx - headRx - 2, headY - 1, 3, 2, WING);
    t.rect(cx - headRx - 1, headY + 1, 2, 2, CREST);
    t.rect(cx + headRx - 1, headY - 1, 3, 2, WING);
    t.rect(cx + headRx - 1, headY + 1, 2, 2, CREST);
    // Spiky coral dorsal mohawk fin on top
    t.rect(cx - 1, headY - headRy - 4, 3, 5, CREST);
    t.rect(cx - 4, headY - headRy - 2, 2, 3, WING);
    t.rect(cx + 3, headY - headRy - 2, 2, 3, WING);
    // Wide frog head
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY + 2, headRx * 0.72, headRy * 0.45, BELLY);
    // Protruding eye sockets on upper-left & upper-right brow!
    t.ellipse(cx - 5, headY - 3, 2.8, 2.8, BODY);
    t.ellipse(cx + 5, headY - 3, 2.8, 2.8, BODY);
  } else if (style === "gryphon") {
    // Classic Stormwind snowy-WHITE eagle head & feathered ruff on golden lion body!
    t.ellipse(cx, headY + 3, headRx + 1, 3, BELLY); // white eagle neck ruff
    t.ellipse(cx, headY, headRx, headRy, WHITE);
    t.ellipse(cx, headY + 1, headRx - 1, headRy - 1, BELLY);
    // Swept snowy-white eagle ear-tufts & subtle feathered crown tuft (no flat yellow block, #407)
    t.rect(cx - 7, headY - 6, 3, 3, WHITE);
    t.rect(cx + 4, headY - 6, 3, 3, WHITE);
    t.rect(cx - 1, headY - 6, 2, 1, WHITE);
  } else if (style === "moonkin") {
    // Horned-owl head with dramatic V-brow + branching wooden druid antlers!
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY - 1, headRx * 0.75, headRy * 0.55, BELLY);
    // Dramatic V-shaped horned-owl feathery brow
    t.line(cx - 6, headY - 4, cx - 1, headY - 2, SHADE);
    t.line(cx + 6, headY - 4, cx + 1, headY - 2, SHADE);
    // Branching druid antlers (3-point on adult, kept inside 32x32 frame on upward bobs)
    const antTop = Math.max(2, headY - 9);
    t.line(cx - 4, headY - 5, cx - 8, antTop + 1, CREST);
    t.line(cx + 4, headY - 5, cx + 8, antTop + 1, CREST);
    if (isAdult) {
      t.rect(cx - 10, antTop + 1, 2, 2, CREST);
      t.rect(cx - 7, antTop, 2, 2, CREST);
      t.rect(cx + 8, antTop + 1, 2, 2, CREST);
      t.rect(cx + 5, antTop, 2, 2, CREST);
    }
  } else if (style === "whelpling") {
    // Dragon head with cheek spikes & thick tapered curved dragon horns (not thin antennae!)
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY - 2, headRx * 0.5, headRy * 0.3, hex("#f05a4d"));
    t.rect(cx - headRx - 1, headY + 1, 2, 2, CREST); // cheek spikes
    t.rect(cx + headRx - 1, headY + 1, 2, 2, CREST);
    // Thick tapered dragon horns (2px base -> 1px swept tip, clamped inside frame)
    const hornY = Math.max(2, headY - 8);
    t.rect(cx - 5, headY - 6, 3, 3, CREST);
    t.rect(cx - 7, hornY, 2, 2, CREST);
    t.rect(cx + 2, headY - 6, 3, 3, CREST);
    t.rect(cx + 5, hornY, 2, 2, CREST);
    if (isAdult) {
      t.set(cx - 8, Math.max(2, hornY - 1), ...BEAK);
      t.set(cx + 7, Math.max(2, hornY - 1), ...BEAK);
    }
  } else if (style === "ram") {
    // Fluffy sheep head + thick C-curved Dun Morogh spiral ram horns!
    t.ellipse(cx, headY, headRx - 0.5, headRy - 0.5, BODY);
    t.ellipse(cx, headY - 4, 5, 2.5, BELLY); // wool head tuft
    // Droopy little sheep ears
    t.rect(cx - 7, headY + 1, 2, 2, SHADE);
    t.rect(cx + 5, headY + 1, 2, 2, SHADE);
    // Thick C-curved golden spiral horns wrapping the sides of the head!
    t.rect(cx - 8, headY - 5, 4, 2, CREST);
    t.rect(cx - 10, headY - 3, 3, 4, CREST);
    t.rect(cx + 4, headY - 5, 4, 2, CREST);
    t.rect(cx + 7, headY - 3, 3, 4, CREST);
    if (isAdult) {
      t.rect(cx - 9, headY + 1, 3, 2, CREST);
      t.rect(cx + 6, headY + 1, 3, 2, CREST);
    }
  } else if (style === "clockwork") {
    // Cute rounded brass squirrel head with chubby cheeks & rounded brass ears!
    t.ellipse(cx, headY, headRx, headRy - 0.5, BODY);
    t.ellipse(cx, headY + 2, headRx * 0.72, 2.2, BELLY); // chubby squirrel cheeks
    // Rounded brass squirrel ears (not tall rectangles!)
    t.ellipse(cx - 5, headY - 5, 2.3, 2.5, SHADE);
    t.ellipse(cx + 5, headY - 5, 2.3, 2.5, SHADE);
    t.set(cx - 5, headY - 5, ...CREST);
    t.set(cx + 5, headY - 5, ...CREST);
    // Cute tiny bucktooth / squirrel nose accent
    t.set(cx, headY + 1, ...SHADE);
  } else if (style === "wolf") {
    // Pointed Frostwolf head with crisp triangular wolf ears & fluffy cheek tufts!
    t.ellipse(cx, headY, headRx, headRy - 0.5, BODY);
    t.ellipse(cx, headY + 2, headRx * 0.72, 2.5, BELLY); // snowy wolf cheeks/muzzle
    // Tapered triangular wolf ears (4px base -> 1px point, not flat rectangles!)
    t.rect(cx - 7, headY - 6, 4, 3, SHADE);
    t.rect(cx - 6, headY - 8, 2, 2, SHADE);
    t.set(cx - 6, headY - 9, ...SHADE);
    t.rect(cx - 5, headY - 7, 1, 3, CREST);
    t.rect(cx + 3, headY - 6, 4, 3, SHADE);
    t.rect(cx + 4, headY - 8, 2, 2, SHADE);
    t.set(cx + 5, headY - 9, ...SHADE);
    t.rect(cx + 4, headY - 7, 1, 3, CREST);
    if (isAdult) t.ellipse(cx, headY - 5, 4, 2, CREST);
  } else if (style === "pug") {
    // Round fawn pug head with clean hat-ready crown, velvety dark floppy ears, forehead wrinkle & dark muzzle mask!
    const earLift = (row === 1 || row === 7 || (row === 18 && frame === 2)) ? -1 : 0;
    // Floppy velvety charcoal ears draping neatly on each side
    t.rect(cx - headRx - 1, headY - 3 + earLift, 3, 4, WING);
    t.rect(cx - headRx, headY + 1 + earLift, 2, 1, WING);
    t.rect(cx + headRx - 2, headY - 3 + earLift, 3, 4, WING);
    t.rect(cx + headRx - 2, headY + 1 + earLift, 2, 1, WING);
    // Round fawn head with warm crown highlight
    t.ellipse(cx, headY, headRx, headRy - 0.5, BODY);
    t.ellipse(cx, headY - 2, headRx * 0.62, 2.2, BELLY);
    // Cute pug forehead wrinkle
    t.rect(cx - 2, headY - 3, 4, 1, SHADE);
    // Classic dark pug muzzle mask
    t.ellipse(cx, headY + 2, isAdult ? 3.5 : 3.0, 2.2, WING);
  } else if (style === "raptor") {
    // Sleek narrower reptilian head + vibrant sweeping crimson/gold Darkspear feather plumes!
    headRx = isAdult ? 6 : 5.2;
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY + 2, headRx * 0.6, 2.2, BELLY);
    // Bold feathered head mohawk plumes (clamped safely inside 32x32 top border)
    const plumeTop = Math.max(2, headY - 9);
    t.rect(cx - 1, plumeTop, 3, Math.max(4, headY - 4 - plumeTop), CREST);
    t.rect(cx - 4, Math.max(3, headY - 8), 2, 4, BEAK);
    t.rect(cx + 2, Math.max(3, headY - 8), 2, 4, BEAK);
    if (isAdult) {
      t.rect(cx - 2, plumeTop, 4, 2, CREST);
    }
  } else if (style === "duskbat") {
    // Huge pointed TRIANGULAR Tirisfal bat ears with lavender inner ear (clamped inside top border)
    const earTipY = Math.max(2, headY - 9);
    t.rect(cx - 8, headY - 6, 5, 3, SHADE);
    t.rect(cx - 8, Math.max(3, headY - 8), 4, 2, SHADE);
    t.rect(cx - 8, earTipY, 2, 2, SHADE);
    t.rect(cx - 7, Math.max(3, headY - 8), 2, 4, CREST);
    t.rect(cx + 3, headY - 6, 5, 3, SHADE);
    t.rect(cx + 4, Math.max(3, headY - 8), 4, 2, SHADE);
    t.rect(cx + 6, earTipY, 2, 2, SHADE);
    t.rect(cx + 5, Math.max(3, headY - 8), 2, 4, CREST);
    t.ellipse(cx, headY, headRx, headRy - 0.5, BODY);
    t.ellipse(cx, headY + 1, headRx * 0.6, 2.5, BELLY);
  } else if (style === "galestrider") {
    // Graceful sky-blue wind-bird head with tapered, sweeping feathered crest plumes (#366)
    t.ellipse(cx, headY, headRx - 0.5, headRy - 0.5, BODY);
    t.ellipse(cx, headY + 1, headRx * 0.65, headRy * 0.55, BELLY);
    // Swept side cheek feathers (tapered, not boxy squares)
    t.rect(cx - 6, headY - 4, 2, 2, WING);
    t.set(cx - 7, headY - 5, ...WING);
    t.set(cx - 5, headY - 5, ...CREST);
    t.rect(cx + 4, headY - 4, 2, 2, WING);
    t.set(cx + 6, headY - 5, ...WING);
    t.set(cx + 4, headY - 5, ...CREST);
    // Tapered central feathered wind-plume (fans gently upward with golden tips)
    t.rect(cx - 2, headY - 6, 4, 2, WING);
    t.rect(cx - 1, headY - 8, 2, 3, CREST);
    t.set(cx - 2, headY - 7, ...CREST);
    t.set(cx + 1, headY - 7, ...CREST);
    t.set(cx, headY - 9, ...CREST);
    if (isAdult) {
      t.set(cx - 3, headY - 8, ...WING);
      t.set(cx + 2, headY - 8, ...WING);
      t.set(cx, headY - 10, ...BELLY);
    }
  } else if (style === "firelord") {
    // Lil' Firelord (Ragnaros): unhelmed blazing flame crown & craggy volcanic charcoal brow ridges (hats/crowns equip cleanly without helmet clash!)
    const brow = hex("#36282c");
    const flicker = (frame % 2 === 0) ? 0 : 1;
    const flameTop = Math.max(2, headY - (isAdult ? 8 : 7) - flicker);
    t.ellipse(cx, headY - 1, headRx + 1.0, headRy + 1.0, BODY);
    t.rect(cx - 3, flameTop + 2, 6, 3, BODY);
    t.rect(cx - 2, flameTop + 1, 4, 3, CREST);
    t.rect(cx - 1, flameTop, 2, 2, BELLY);
    t.rect(cx - 5, Math.max(2, headY - (isAdult ? 6 : 5)), 2, 3, CREST);
    t.rect(cx + 3, Math.max(2, headY - (isAdult ? 6 : 5)), 2, 3, CREST);
    // Fiery inner elemental head + volcanic charcoal brow ridges
    t.ellipse(cx, headY, headRx - 0.5, headRy - 0.5, BODY);
    t.ellipse(cx, headY + 1, headRx * 0.68, headRy * 0.58, CREST);
    t.rect(cx - 5, headY - 3, 4, 1, brow);
    t.rect(cx + 1, headY - 3, 4, 1, brow);
  }

  // 5. Legs / Feet (hidden when sleeping)
  if (row !== 3) {
    const footY = baseY + (isAdult ? 8 : 6);
    if (style === "murloc") {
      // Wide splayed webbed frog feet!
      t.rect(cx - 6 + legPhase, footY, 5, 3, SHADE);
      t.rect(cx + 1 - legPhase, footY, 5, 3, SHADE);
      t.set(cx - 6 + legPhase, footY + 2, ...WING);
      t.set(cx + 5 - legPhase, footY + 2, ...WING);
    } else if (style === "ram") {
      // Dark charcoal mountain hooves
      t.rect(cx - 4 + legPhase, footY, 3, 3, BEAK);
      t.rect(cx + 1 - legPhase, footY, 3, 3, BEAK);
    } else if (style === "gryphon" || style === "galestrider" || style === "raptor") {
      // Golden/clawed bird & raptor talons
      t.rect(cx - 4 + legPhase, footY, 3, 3, BEAK);
      t.rect(cx + 1 - legPhase, footY, 3, 3, BEAK);
    } else if (style === "firelord") {
      // Swirling molten flame vortex instead of legs!
      const swirl = (frame % 2 === 0) ? 0 : 1;
      t.rect(cx - 5 + swirl, footY - 1, 10, 2, BODY);
      t.rect(cx - 4 - swirl, footY + 1, 8, 2, SHADE);
      t.rect(cx - 2 + swirl, footY, 4, 2, CREST);
      t.rect(cx - 1, footY + 2, 2, 1, BELLY);
    } else {
      t.rect(cx - 4 + legPhase, footY, 3, 3, SHADE);
      t.rect(cx + 1 - legPhase, footY, 3, 3, SHADE);
    }
  }

  // 6. Expressive Eyes & Mouth per Row!
  const isMurloc = style === "murloc";
  const exL = (isMurloc ? (cx - 5) : (cx - 3)) + eyeShiftX;
  const exR = (isMurloc ? (cx + 4) : (cx + 2)) + eyeShiftX;
  const ey = isMurloc ? (headY - 3) : headY;

  if (row === 3 || (row === 17 && frame === 2) || (row === 19 && frame === 1)) {
    // Sleeping / cozy stretch sigh / cozy groom: closed cozy eyes (- -)
    t.rect(exL - 1, ey, 3, 1, OUTLINE);
    t.rect(exR, ey, 3, 1, OUTLINE);
    if (row === 17 || row === 19) {
      t.rect(exL - 1, ey + 2, 2, 1, BLUSH);
      t.rect(exR + 1, ey + 2, 2, 1, BLUSH);
    }
  } else if (row === 1 || row === 7 || (row === 17 && frame === 1) || (row === 18 && frame === 2) || (row === 19 && frame === 2)) {
    // Happy / Emote / Stretch peak / Mini-hop / Cozy groom smile: joyful arc eyes (^ ^) + rosy blush
    t.rect(exL - 1, ey, 1, 1, OUTLINE);
    t.rect(exL, ey - 1, 1, 1, OUTLINE);
    t.rect(exL + 1, ey, 1, 1, OUTLINE);
    t.rect(exR, ey, 1, 1, OUTLINE);
    t.rect(exR + 1, ey - 1, 1, 1, OUTLINE);
    t.rect(exR + 2, ey, 1, 1, OUTLINE);
    t.rect(exL - 1, ey + 2, 2, 1, BLUSH);
    t.rect(exR + 1, ey + 2, 2, 1, BLUSH);
  } else if (row === 4) {
    // Scared: wide O O eyes
    t.rect(exL - 1, ey - 1, 3, 3, WHITE);
    t.rect(exR, ey - 1, 3, 3, WHITE);
    t.set(exL, ey, ...OUTLINE);
    t.set(exR + 1, ey, ...OUTLINE);
  } else if (row === 5) {
    // Grumpy: furrowed brows > <
    t.rect(exL - 1, ey, 2, 2, EYE);
    t.rect(exR + 1, ey, 2, 2, EYE);
    t.line(exL - 1, ey - 2, exL + 1, ey - 1, OUTLINE);
    t.line(exR + 2, ey - 2, exR, ey - 1, OUTLINE);
  } else {
    // Idle / Eat / Walk / Idle variants: species-styled blinking eyes
    const blink = ((row === 0 || row === 16) && frame === 3);
    if (blink) {
      t.rect(exL - 1, ey, 3, 1, OUTLINE);
      t.rect(exR, ey, 3, 1, OUTLINE);
    } else if (isMurloc) {
      // Big bulbous yellow-white Murloc eyes with dark pupils!
      t.rect(exL - 1, ey - 1, 3, 3, EYE);
      t.rect(exR - 1, ey - 1, 3, 3, EYE);
      t.set(exL, ey, ...OUTLINE);
      t.set(exR, ey, ...OUTLINE);
      t.set(exL - 1, ey - 1, ...WHITE);
      t.set(exR - 1, ey - 1, ...WHITE);
    } else if (style === "clockwork") {
      // Glowing cyan optic lenses inside dark brass rings!
      t.rect(exL - 1, ey - 1, 3, 3, OUTLINE);
      t.rect(exR, ey - 1, 3, 3, OUTLINE);
      t.rect(exL, ey, 1, 1, EYE);
      t.rect(exR + 1, ey, 1, 1, EYE);
      t.set(exL, ey - 1, ...WHITE);
      t.set(exR + 1, ey - 1, ...WHITE);
    } else {
      t.rect(exL - 1, ey - 1, 2, 2, EYE);
      t.rect(exR + 1, ey - 1, 2, 2, EYE);
      t.set(exL - 1, ey - 1, ...WHITE);
      t.set(exR + 1, ey - 1, ...WHITE);
    }
  }

  // 7. Species-specific Beak / Snout / Grin / Fangs!
  const mouthY = isMurloc ? (headY + 1) : ey;
  if ((row === 2 && frame % 2 === 1) || (row === 17 && frame === 1)) {
    t.rect(cx - 2, mouthY + 2, 4, 3, hex("#ff667d"));
    t.rect(cx - 1, mouthY + 2, 2, 1, BEAK);
  } else if (isMurloc) {
    // Huge wide Murloc toothy grin with 3 fangs!
    t.rect(cx - 4, mouthY + 1, 9, 1, OUTLINE);
    t.set(cx - 3, mouthY + 2, ...WHITE);
    t.set(cx, mouthY + 2, ...WHITE);
    t.set(cx + 3, mouthY + 2, ...WHITE);
  } else if (style === "gryphon" || style === "moonkin" || style === "galestrider") {
    // Hooked golden beak
    t.rect(cx - 1, mouthY + 1, 3, 2, BEAK);
    t.set(cx, mouthY + 3, ...BEAK);
  } else if (style === "duskbat") {
    // Cute upturned bat nose + crisp twin vampire fangs!
    t.set(cx, mouthY + 1, ...CREST);
    t.rect(cx - 2, mouthY + 2, 5, 1, OUTLINE);
    t.set(cx - 2, mouthY + 3, ...WHITE);
    t.set(cx + 2, mouthY + 3, ...WHITE);
  } else if (style === "wyvern") {
    // Feline cub nose & cute cat mouth
    t.rect(cx - 1, mouthY + 1, 3, 1, hex("#ff99aa"));
    t.rect(cx - 1, mouthY + 2, 3, 1, OUTLINE);
  } else if (style === "wolf" || style === "ram") {
    t.rect(cx - 1, mouthY + 1, 3, 2, BEAK);
  } else if (style === "pug") {
    // Button nose on dark muzzle + adorable pink tongue blep (tucked away when grumpy/sleeping/scared)
    t.rect(cx - 1, mouthY + 1, 2, 1, OUTLINE);
    if (row !== 3 && row !== 4 && row !== 5) {
      t.rect(cx - 1, mouthY + 3, 2, 2, hex("#ff8aa8"));
      t.set(cx, mouthY + 3, ...hex("#ffb5c8"));
    }
  } else if (style !== "firelord") {
    t.rect(cx - 1, mouthY + 2, 3, 1, OUTLINE);
  }

  // Firelord equipment (pauldrons, rune belt, Adult mini-Sulfuras, sparks) renders independently of mouth state
  if (style === "firelord") {
    const iron = hex("#45383c");
    const ironHi = hex("#7a686e");
    const bronze = hex("#c77b28");
    const pOff = isAdult ? 10 : 8;
    const pY = headY + 4;
    // Left spiked pauldron with glowing molten core pip
    t.rect(cx - pOff, pY, 4, 4, iron);
    t.rect(cx - pOff, pY, 4, 1, bronze);
    t.set(cx - pOff - 1, pY - 1, ...ironHi);
    t.set(cx - pOff + 1, pY + 2, ...CREST);
    // Right spiked pauldron with glowing molten core pip
    t.rect(cx + pOff - 3, pY, 4, 4, iron);
    t.rect(cx + pOff - 3, pY, 4, 1, bronze);
    t.set(cx + pOff + 1, pY - 1, ...ironHi);
    t.set(cx + pOff - 2, pY + 2, ...CREST);
    // Forged iron-and-bronze waist band over the magma core
    t.rect(cx - (isAdult ? 5 : 4), pY + 5, isAdult ? 10 : 8, 2, iron);
    t.rect(cx - 2, pY + 5, 4, 2, bronze);
    t.set(cx, pY + 5, ...BELLY);
    // Adult wields a mini Sulfuras, Hand of Ragnaros on his right side (pulled inward so hammer never clips x=31)
    if (isAdult) {
      const hx = Math.min(25, cx + 9);
      const hy = pY - 2;
      t.rect(hx, hy + 2, 2, 9, ironHi); // hammer haft
      t.rect(hx - 2, hy - 2, 6, 4, bronze); // spiked hammer head
      t.rect(hx - 1, hy - 1, 4, 2, BODY); // molten hammer core
      t.set(hx, hy - 1, ...BELLY); // bright core spark
      t.set(hx - 2, hy - 3, ...CREST); // top-left spike
      t.set(hx + 3, hy - 3, ...CREST); // top-right spike
      t.set(hx + 4, hy, ...CREST); // side spike
    }
    // Flickering magma sparks around base
    const sparkShift = (frame % 2 === 0) ? 0 : 1;
    t.set(cx - 6 + sparkShift, 25, ...BELLY);
    t.set(cx + 6 - sparkShift, 24, ...CREST);
  }

  t.outline(OUTLINE);
  return t;
}

// Row 8: right-facing side-profile workshop/crafting swing cycle (wind-up -> strike -> recoil)
function drawPetSideWorkFrame(pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const EYE = hex(pal.eye);
  const WHITE = hex("#ffffff");
  const BLUSH = hex("#ff8ca6", 180);

  // Frame dynamics: 0=wind-up, 1=peak wind-up, 2=STRIKE forward, 3=impact bounce/recover
  const leanX = frame === 0 ? -1 : (frame === 1 ? -2 : (frame === 2 ? 2 : 1));
  const bobY = frame === 1 ? -1 : (frame === 2 ? 1 : 0);
  const wingLift = frame <= 1 ? -2 : (frame === 2 ? 1 : 0);

  const cx = 14 + leanX;
  const baseY = (isAdult ? 19 : 20) + bobY;

  // Ground shadow
  t.ellipse(15, 29, isAdult ? 9 : 7, 2, [20, 16, 30, 85]);

  // Tail trailing left (balancing the swing)
  const tailWag = frame <= 1 ? 1 : -1;
  drawSideTail(t, pal, isAdult, cx, baseY, tailWag, "work");

  // Far-side wing tucked behind back (lifts on wind-up)
  if (pal.winged) {
    const ww = isAdult ? 6 : 4;
    const wh = isAdult ? 4 : 3;
    t.ellipse(cx - 4, baseY - 2 + wingLift, ww, wh, WING);
  }

  // Plump side-profile body facing right
  const bodyRx = isAdult ? 7.5 : 6;
  const bodyRy = isAdult ? 6.5 : 5.5;
  t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
  t.ellipse(cx + 0.5, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
  // Front-facing belly patch on right chest
  t.ellipse(cx + 3, baseY + 2, bodyRx * 0.45, bodyRy * 0.58, BELLY);

  // Legs planted in stance (left back foot, right front foot)
  t.rect(cx - 4, baseY + (isAdult ? 7 : 6), 3, 3, SHADE);
  t.rect(cx + 2, baseY + (isAdult ? 7 : 6), 3, 3, SHADE);

  // Side-profile head shifted right & leaning into the work
  const hx = cx + 2 + (frame === 2 ? 1 : 0);
  const hy = baseY - (isAdult ? 6 : 5) + (frame === 2 ? 1 : 0);
  drawSideHead(t, pal, isAdult, hx, hy, frame === 2 ? "squint" : "normal");

  // Active front paw / wing swinging from raised wind-up to forward strike!
  if (frame === 0) {
    t.ellipse(cx + 3, baseY - 4, 3, 2, BODY);
    t.rect(cx + 2, baseY - 6, 3, 2, CREST);
  } else if (frame === 1) {
    t.ellipse(cx + 3, baseY - 5, 3, 2, BODY);
    t.rect(cx + 3, baseY - 7, 3, 2, CREST);
  } else if (frame === 2) {
    // Swung down & forward right into the workshop prop!
    t.ellipse(cx + 7, baseY + 1, 3, 2, BODY);
    t.rect(cx + 8, baseY + 1, 3, 2, CREST);
  } else {
    t.ellipse(cx + 6, baseY - 1, 3, 2, BODY);
    t.rect(cx + 7, baseY - 1, 2, 2, CREST);
  }

  t.outline(OUTLINE);
  return t;
}

// Helper: shared right-facing side-profile head, ears/horns/crest, snout/beak, and single eye
function drawSideHead(t, pal, isAdult, hx, hy, eyeMode) {
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const EYE = hex(pal.eye);
  const WHITE = hex("#ffffff");
  const BLUSH = hex("#ff8ca6", 180);

  const headRx = isAdult ? 6.5 : 5.5;
  const headRy = isAdult ? 5.5 : 5;
  if (pal.style === "wyvern") {
    // Lion mane collar + rounded feline ear (no antennae!)
    t.ellipse(hx - 1, hy, headRx + 1.5, headRy + 1.2, CREST);
    t.ellipse(hx - 3, hy - 5, 2, 2, BODY);
    t.ellipse(hx + 1, hy, headRx - 0.5, headRy - 0.5, BODY);
  } else if (pal.style === "gryphon") {
    // Snowy-white Stormwind eagle head
    t.ellipse(hx, hy, headRx, headRy, WHITE);
    t.ellipse(hx, hy + 1, headRx - 1, headRy - 1, BELLY);
    t.rect(hx - 5, hy - 6, 3, 3, WHITE);
    t.rect(hx - 1, hy - 6, 2, 1, WHITE);
  } else if (pal.style === "murloc") {
    // Bulbous Murloc head + cheek gill frill + dorsal mohawk
    t.rect(hx - 4, hy - 7, 3, 4, WING);
    t.rect(hx - 1, hy - 8, 3, 5, CREST);
    t.ellipse(hx, hy, headRx + 1, headRy, BODY);
    t.rect(hx - 3, hy + 1, 3, 2, WING); // cheek gill fin
    t.ellipse(hx + 2, hy - 3, 2.5, 2.5, BODY); // protruding eye socket
  } else {
    t.ellipse(hx, hy, headRx, headRy, BODY);
    t.ellipse(hx + 1, hy - 2, headRx * 0.45, headRy * 0.35, BELLY);
  }

  if (pal.style === "galestrider") {
    // Swept feathered wind-bird crest plumes tapering backward (#366)
    t.rect(hx - 4, hy - 5, 4, 2, WING);
    t.rect(hx - 6, hy - 6, 4, 2, CREST);
    t.set(hx - 7, hy - 7, ...CREST);
    if (isAdult) {
      t.rect(hx - 3, hy - 7, 3, 2, CREST);
      t.set(hx - 5, hy - 8, ...BELLY);
    }
  } else if (pal.style === "moonkin") {
    t.line(hx - 2, hy - 5, hx - 6, hy - 9, CREST);
    t.line(hx + 1, hy - 5, hx - 1, hy - 9, CREST);
    if (isAdult) t.rect(hx - 7, hy - 9, 2, 2, CREST);
  } else if (pal.style === "whelpling") {
    // Thick tapered swept dragon horn in side profile
    t.rect(hx - 5, hy - 6, 3, 3, CREST);
    t.rect(hx - 7, hy - 8, 2, 2, CREST);
    if (isAdult) t.set(hx - 8, hy - 9, ...BEAK);
  } else if (pal.style === "raptor") {
    t.rect(hx - 2, hy - 8, 3, 5, CREST);
    t.rect(hx - 5, hy - 7, 3, 3, BEAK);
  } else if (pal.style === "ram") {
    // Curled golden spiral horn on side of head
    t.rect(hx - 5, hy - 6, 5, 2, CREST);
    t.rect(hx - 6, hy - 4, 3, 4, CREST);
    if (isAdult) t.rect(hx - 4, hy - 1, 3, 2, CREST);
  } else if (pal.style === "duskbat") {
    // Pointed triangular Tirisfal bat ear in side profile (clamped inside top border)
    const earTop = Math.max(2, hy - 9);
    t.rect(hx - 6, hy - 6, 4, 3, SHADE);
    t.rect(hx - 6, Math.max(3, hy - 8), 3, 2, SHADE);
    t.rect(hx - 6, earTop, 2, 2, SHADE);
    t.rect(hx - 5, Math.max(3, hy - 8), 1, 4, CREST);
  } else if (pal.style === "firelord") {
    // Lil' Firelord side-profile: unhelmed blazing crown flame, volcanic charcoal brow & spiked shoulder pauldron
    const iron = hex("#45383c");
    const ironHi = hex("#7a686e");
    const bronze = hex("#c77b28");
    const flameTop = Math.max(2, hy - (isAdult ? 7 : 6));
    t.rect(hx - 4, flameTop + 2, 6, 3, BODY);
    t.rect(hx - 3, flameTop + 1, 4, 3, CREST);
    t.rect(hx - 2, flameTop, 2, 2, BELLY);
    t.rect(hx, hy - 3, 4, 1, iron);
    // Dark spiked shoulder pauldron tucked at the neck/shoulder
    t.rect(hx - 5, hy + 4, 5, 4, iron);
    t.rect(hx - 5, hy + 4, 5, 1, bronze);
    t.set(hx - 6, hy + 3, ...ironHi);
    t.set(hx - 3, hy + 6, ...CREST);
  } else if (pal.style === "wolf") {
    // Pointed triangular Frostwolf ear in side profile
    t.rect(hx - 6, hy - 6, 4, 3, SHADE);
    t.rect(hx - 5, hy - 8, 2, 2, SHADE);
    t.set(hx - 5, hy - 9, ...SHADE);
    t.rect(hx - 4, hy - 7, 1, 3, CREST);
  } else if (pal.style === "clockwork") {
    // Cute rounded brass squirrel ear in side profile
    t.ellipse(hx - 4, hy - 5, 2.2, 2.5, SHADE);
    t.set(hx - 4, hy - 5, ...CREST);
  } else if (pal.style === "pug") {
    // Floppy dark pug ear on side of head + forehead wrinkle + red collar & gold tag at throat
    t.rect(hx - 4, hy - 3, 3, 4, WING);
    t.rect(hx - 3, hy + 1, 2, 1, WING);
    t.rect(hx + 1, hy - 3, 2, 1, SHADE);
    if (eyeMode !== "dead") {
      t.rect(hx - 2, hy + 4, 6, 2, CREST);
      t.rect(hx + 2, hy + 6, 2, 2, BEAK);
    }
  }

  // Species side-profile beak / snout jutting RIGHT
  if (pal.style === "gryphon" || pal.style === "moonkin" || pal.style === "galestrider") {
    t.rect(hx + 4, hy, 4, 2, BEAK);
    t.rect(hx + 6, hy + 1, 2, 2, BEAK);
  } else if (pal.style === "murloc") {
    t.rect(hx + 4, hy, 5, 3, BODY);
    t.rect(hx + 3, hy + 2, 6, 1, OUTLINE);
    t.set(hx + 5, hy + 3, ...WHITE);
    t.set(hx + 7, hy + 3, ...WHITE);
  } else if (pal.style === "duskbat") {
    t.rect(hx + 4, hy, 4, 3, BODY);
    t.rect(hx + 4, hy + 2, 4, 1, OUTLINE);
    t.set(hx + 6, hy + 3, ...WHITE);
  } else if (pal.style === "pug") {
    // Short flat dark pug muzzle + tiny pink blep
    t.rect(hx + 4, hy, 3, 3, WING);
    t.set(hx + 6, hy, ...OUTLINE);
    if (eyeMode !== "dead" && eyeMode !== "shock") {
      t.rect(hx + 5, hy + 3, 2, 1, hex("#ff8aa8"));
    }
  } else {
    t.rect(hx + 4, hy, 4, 3, BODY);
    t.rect(hx + 5, hy + 2, 3, 1, SHADE);
    t.set(hx + 6, hy, ...OUTLINE);
  }

  // Single side-profile eye
  const ex = hx + 2;
  const ey = pal.style === "murloc" ? (hy - 3) : (hy - 1);
  if (eyeMode === "squint") {
    t.set(ex - 1, ey - 1, ...OUTLINE);
    t.set(ex, ey, ...OUTLINE);
    t.set(ex - 1, ey + 1, ...OUTLINE);
    t.rect(ex - 1, ey + 2, 2, 1, BLUSH);
  } else if (eyeMode === "shock") {
    t.rect(ex - 1, ey - 1, 3, 3, WHITE);
    t.set(ex, ey, ...OUTLINE);
  } else if (eyeMode === "dead") {
    t.set(ex - 1, ey - 1, ...OUTLINE);
    t.set(ex + 1, ey - 1, ...OUTLINE);
    t.set(ex, ey, ...OUTLINE);
    t.set(ex - 1, ey + 1, ...OUTLINE);
    t.set(ex + 1, ey + 1, ...OUTLINE);
  } else if (eyeMode === "cozy") {
    t.rect(ex - 1, ey, 3, 1, OUTLINE);
    t.rect(ex - 1, ey + 2, 2, 1, BLUSH);
  } else if (eyeMode === "happy") {
    t.set(ex - 1, ey, ...OUTLINE);
    t.set(ex, ey - 1, ...OUTLINE);
    t.set(ex + 1, ey, ...OUTLINE);
    t.rect(ex - 1, ey + 2, 2, 1, BLUSH);
  } else if (pal.style === "murloc") {
    t.rect(ex - 1, ey - 1, 3, 3, EYE);
    t.set(ex, ey, ...OUTLINE);
    t.set(ex - 1, ey - 1, ...WHITE);
  } else {
    t.rect(ex - 1, ey - 1, 2, 2, EYE);
    t.set(ex, ey - 1, ...WHITE);
    t.rect(ex - 1, ey + 2, 2, 1, BLUSH);
  }
}

// Row 9: walk_side (right-facing side-profile 4-frame stride cycle for RoamUI & stealth)
function drawPetSideWalkFrame(pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);

  const bobY = (frame % 2 === 1) ? -2 : 0;
  const stride = frame === 0 ? -2 : (frame === 2 ? 2 : 0);
  const tailWag = (frame % 2 === 0) ? 1 : -1;
  const cx = 15;
  const baseY = (isAdult ? 19 : 20) + bobY;

  t.ellipse(15, 29, isAdult ? 8 : 6.5, 2, [20, 16, 30, 85]);

  // Trailing tail left
  drawSideTail(t, pal, isAdult, cx, baseY, tailWag, "walk");

  // Tucked wing bobbing with stride
  if (pal.winged) {
    t.ellipse(cx - 3, baseY + (frame % 2 === 1 ? -1 : 0), isAdult ? 5.5 : 4, isAdult ? 4 : 3, WING);
  }

  // Alternating stride legs
  const legY = baseY + (isAdult ? 7 : 6);
  t.rect(cx - 3 - stride, legY, 3, 3, SHADE);
  t.rect(cx + 2 + stride, legY, 3, 3, SHADE);

  // Body & belly facing right
  const bodyRx = isAdult ? 7.5 : 6;
  const bodyRy = isAdult ? 6 : 5;
  t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
  t.ellipse(cx + 0.5, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
  t.ellipse(cx + 3, baseY + 2, bodyRx * 0.44, bodyRy * 0.56, BELLY);

  // Head facing right
  drawSideHead(t, pal, isAdult, cx + 3, baseY - (isAdult ? 6 : 5), "normal");

  t.outline(OUTLINE);
  return t;
}

// Row 10: sit_side (cozy right-facing seated side-profile for Campfire rest)
function drawPetSideSitFrame(pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);

  const breatheY = (frame >= 2) ? 1 : 0;
  const cx = 14;
  const baseY = (isAdult ? 21 : 22) + breatheY;

  t.ellipse(15, 29, isAdult ? 9.5 : 7.5, 2, [20, 16, 30, 85]);

  // Relaxed tail curled along the ground left
  drawSideTail(t, pal, isAdult, cx, baseY, 0, "sit");

  // Folded cozy wing
  if (pal.winged) {
    t.ellipse(cx - 3, baseY + 1, isAdult ? 5.5 : 4, isAdult ? 3.5 : 2.8, WING);
  }

  // Plump seated haunches facing right
  const bodyRx = isAdult ? 8 : 6.5;
  const bodyRy = isAdult ? 5.5 : 4.8;
  t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
  t.ellipse(cx + 0.5, baseY + 1, bodyRx - 0.6, bodyRy - 0.6, BODY);
  t.ellipse(cx + 3, baseY + 2, bodyRx * 0.45, bodyRy * 0.55, BELLY);
  // Tucked little front paws resting forward
  t.rect(cx + 4, baseY + 5, 4, 2, SHADE);

  // Cozy head facing right toward campfire (blinks/closes eyes on frames 2-3)
  drawSideHead(t, pal, isAdult, cx + 2, baseY - (isAdult ? 5 : 4), frame >= 2 ? "cozy" : "happy");

  t.outline(OUTLINE);
  return t;
}

// Row 11: fly_side (horizontal right-facing soaring/swimming profile for Flight & Underwater)
function drawPetSideFlyFrame(pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);

  const bobY = (frame === 1) ? -2 : (frame === 3 ? 1 : 0);
  const flapY = frame === 0 ? -5 : (frame === 1 ? -7 : (frame === 2 ? 2 : -2));
  const tailWave = (frame % 2 === 0) ? -1 : 1;
  const cx = 13;
  const baseY = 18 + bobY;
  const isBird = (pal.style === "galestrider" || pal.style === "gryphon");

  // Streaming horizontal tail left
  drawSideTail(t, pal, isAdult, cx, baseY, tailWave, "fly");

  // Far-side wing sweeping visibly above the back for winged species
  if (pal.winged) {
    const farY = baseY + flapY - 3;
    t.ellipse(cx + 1, farY, isAdult ? 5.2 : 4.0, isAdult ? 2.8 : 2.2, SHADE);
    t.rect(cx - 3, farY - 2, isAdult ? 5 : 4, 2, SHADE);
  }

  // Streamlined horizontal torso facing right (slightly more compact on winged birds so neck & wings stand out)
  const bodyRx = isAdult ? (isBird ? 7.0 : 7.8) : (isBird ? 5.6 : 6.2);
  const bodyRy = isAdult ? (isBird ? 4.3 : 4.8) : (isBird ? 3.5 : 4.0);
  t.ellipse(cx, baseY + 1, bodyRx, bodyRy, SHADE);
  t.ellipse(cx, baseY, bodyRx - 0.6, bodyRy - 0.6, BODY);
  t.ellipse(cx + 1, baseY + 2, bodyRx * 0.55, bodyRy * 0.45, BELLY);

  // Subtle neck bridge lifting the head forward-up so head silhouette separates cleanly from torso
  t.ellipse(cx + 4, baseY - 2, isAdult ? 3.2 : 2.6, isAdult ? 2.8 : 2.4, BODY);

  // Tucked legs/talons streaming back-down (winged species) or kicking (non-winged)
  if (isBird) {
    t.rect(cx - 5, baseY + 3, 4, 2, BEAK);
    t.rect(cx - 6, baseY + 4, 2, 1, SHADE);
  } else if (pal.winged) {
    t.rect(cx - 5, baseY + 4, 4, 2, SHADE);
  } else if (pal.style !== "murloc") {
    t.rect(cx - 7, baseY + 2 + tailWave, 4, 2, SHADE);
  }

  // Head reaching forward-right & lifted cleanly above the chest
  drawSideHead(t, pal, isAdult, cx + 6, baseY - 5, frame === 1 ? "happy" : "normal");

  // Near-side wing sweeping up/back with layered feather tips (or paddling paw for non-winged)!
  if (pal.winged) {
    const wy = baseY + flapY;
    if (flapY < 0) {
      // Upstroke / soar: angled feathered wing sweeping UP and BACK from shoulder
      t.ellipse(cx - 2, wy + 1, isAdult ? 5.5 : 4.2, isAdult ? 3.0 : 2.3, WING);
      t.rect(cx - 7, wy - 2, isAdult ? 6 : 5, 2, WING);
      t.rect(cx - 9, wy - 3, isAdult ? 4 : 3, 2, SHADE);
      t.rect(cx - 5, wy, isAdult ? 5 : 4, 1, BELLY);
    } else {
      // Downstroke: wing sweeping DOWN and BACK with clear feather steps
      t.ellipse(cx - 2, wy + 1, isAdult ? 5.5 : 4.2, isAdult ? 3.0 : 2.3, WING);
      t.rect(cx - 7, wy + 2, isAdult ? 6 : 5, 2, SHADE);
      t.rect(cx - 4, wy, isAdult ? 4 : 3, 1, BELLY);
    }
  } else {
    t.ellipse(cx + 2, baseY + 3 + (frame % 2 === 0 ? -1 : 1), 3, 2, BODY);
  }

  t.outline(OUTLINE);
  return t;
}

// Row 12: idle_back — back-facing companion view for rotatable Wardrobe preview (#365)
function drawPetBackFrame(pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);

  const cx = 16;
  const bob = (frame === 1 || frame === 3) ? -1 : 0;
  const baseY = (isAdult ? 17 : 18) + bob;
  const style = pal.style;

  // Soft ground shadow
  t.ellipse(cx, 28, isAdult ? 8 : 6.5, 2.2, hex("#0a0c12", 110));

  // Legs / Feet (or molten vortex for Firelord)
  const footY = baseY + (isAdult ? 8 : 6);
  if (style === "firelord") {
    const swirl = (frame % 2 === 0) ? 0 : 1;
    t.rect(cx - 5 + swirl, footY - 1, 10, 2, BODY);
    t.rect(cx - 4 - swirl, footY + 1, 8, 2, SHADE);
    t.rect(cx - 2 + swirl, footY, 4, 2, CREST);
    t.rect(cx - 1, footY + 2, 2, 1, BELLY);
  } else if (style === "murloc") {
    t.rect(cx - 6, footY, 5, 3, SHADE);
    t.rect(cx + 1, footY, 5, 3, SHADE);
  } else if (style === "gryphon" || style === "galestrider" || style === "raptor" || style === "ram") {
    t.rect(cx - 4, footY, 3, 3, BEAK);
    t.rect(cx + 1, footY, 3, 3, BEAK);
  } else {
    t.rect(cx - 4, footY, 3, 3, SHADE);
    t.rect(cx + 1, footY, 3, 3, SHADE);
  }

  // Back torso (rich shaded back without front belly patch)
  const bodyRx = isAdult ? 7.2 : 5.8;
  const bodyRy = isAdult ? 6.4 : 5.2;
  t.ellipse(cx, baseY + 2, bodyRx, bodyRy, SHADE);
  t.ellipse(cx, baseY + 1, bodyRx - 0.8, bodyRy - 0.8, BODY);

  // Folded wings or species back features
  if (style === "gryphon" || style === "moonkin" || style === "galestrider") {
    const wy = baseY;
    t.ellipse(cx - 5, wy + 1, isAdult ? 4.2 : 3.4, isAdult ? 5.0 : 4.0, WING);
    t.ellipse(cx + 5, wy + 1, isAdult ? 4.2 : 3.4, isAdult ? 5.0 : 4.0, WING);
    t.ellipse(cx - 5, wy + 2, 2.2, 2.8, SHADE);
    t.ellipse(cx + 5, wy + 2, 2.2, 2.8, SHADE);
  } else if (style === "wyvern" || style === "whelpling" || style === "duskbat" || style === "onyxian") {
    const wy = baseY;
    t.ellipse(cx - 6, wy, isAdult ? 4.8 : 3.8, isAdult ? 4.2 : 3.4, WING);
    t.ellipse(cx + 6, wy, isAdult ? 4.8 : 3.8, isAdult ? 4.2 : 3.4, WING);
    t.line(cx - 4, wy - 2, cx - 9, wy - 4, SHADE);
    t.line(cx + 4, wy - 2, cx + 9, wy - 4, SHADE);
  } else if (style === "clockwork") {
    // Brass wind-up key on back!
    const keyTurn = (frame % 2 === 0) ? 0 : 1;
    t.rect(cx - 1, baseY, 2, 3, CREST);
    t.rect(cx - 4, baseY - 2 + keyTurn, 3, 3, CREST);
    t.rect(cx + 1, baseY - 2 + keyTurn, 3, 3, CREST);
    t.set(cx - 3, baseY - 1 + keyTurn, ...SHADE);
    t.set(cx + 2, baseY - 1 + keyTurn, ...SHADE);
  } else if (style === "murloc") {
    // Iconic dorsal spine fin running down the back
    t.rect(cx - 1, baseY - 4, 2, 10, WING);
    t.rect(cx - 1, baseY - 2, 2, 2, CREST);
    t.rect(cx - 1, baseY + 2, 2, 2, CREST);
  } else if (style === "firelord") {
    // Forged pauldrons & back flames
    const iron = hex("#45383c");
    const bronze = hex("#c77b28");
    t.rect(cx - 8, baseY - 2, 4, 4, iron);
    t.rect(cx + 4, baseY - 2, 4, 4, iron);
    t.rect(cx - 7, baseY - 1, 2, 2, bronze);
    t.rect(cx + 5, baseY - 1, 2, 2, bronze);
    t.ellipse(cx, baseY + 1, 3.2, 3.8, CREST);
  }

  // Species tail seen prominently from behind
  const tailWag = (frame === 1) ? 1 : (frame === 3 ? -1 : 0);
  drawBackTail(t, pal, cx, baseY, tailWag);

  // Back of head (no eyes/mouth — clean back silhouette + ears/horns/crest)
  const headY = baseY - (isAdult ? 6 : 5);
  const headRx = isAdult ? 6.0 : 5.4;
  const headRy = isAdult ? 5.2 : 4.8;
  t.ellipse(cx, headY, headRx, headRy, BODY);
  t.ellipse(cx, headY + 1, headRx - 1.2, headRy - 1.4, SHADE);
  t.ellipse(cx, headY - 1, headRx - 1.4, headRy - 1.8, BODY);

  if (style === "gryphon") {
    t.rect(cx - 6, headY - 6, 3, 4, WING);
    t.rect(cx + 3, headY - 6, 3, 4, WING);
  } else if (style === "galestrider") {
    // Swept feathered crest from behind
    t.rect(cx - 2, headY - 6, 4, 2, WING);
    t.rect(cx - 1, headY - 8, 2, 3, CREST);
    t.set(cx - 2, headY - 7, ...CREST);
    t.set(cx + 1, headY - 7, ...CREST);
    t.set(cx, headY - 9, ...CREST);
    if (isAdult) t.set(cx, headY - 10, ...BELLY);
  } else if (style === "moonkin") {
    t.line(cx - 3, headY - 4, cx - 7, headY - 9, CREST);
    t.line(cx + 3, headY - 4, cx + 7, headY - 9, CREST);
  } else if (style === "ram") {
    t.rect(cx - 8, headY - 4, 4, 3, CREST);
    t.rect(cx + 4, headY - 4, 4, 3, CREST);
    t.rect(cx - 8, headY - 1, 2, 3, CREST);
    t.rect(cx + 6, headY - 1, 2, 3, CREST);
  } else if (style === "wolf" || style === "gnoll" || style === "corehound") {
    t.rect(cx - 6, headY - 7, 3, 4, SHADE);
    t.rect(cx + 3, headY - 7, 3, 4, SHADE);
    t.set(cx - 5, headY - 8, ...BODY);
    t.set(cx + 4, headY - 8, ...BODY);
  } else if (style === "duskbat") {
    t.rect(cx - 7, headY - 8, 3, 5, SHADE);
    t.rect(cx + 4, headY - 8, 3, 5, SHADE);
    t.set(cx - 6, headY - 9, ...SHADE);
    t.set(cx + 5, headY - 9, ...SHADE);
  } else if (style === "whelpling" || style === "onyxian" || style === "wyvern") {
    t.rect(cx - 6, headY - 7, 3, 3, CREST);
    t.rect(cx + 3, headY - 7, 3, 3, CREST);
    t.set(cx - 7, headY - 8, ...CREST);
    t.set(cx + 6, headY - 8, ...CREST);
  } else if (style === "raptor") {
    t.rect(cx - 1, headY - 8, 2, 4, CREST);
    t.rect(cx - 3, headY - 6, 2, 3, BEAK);
    t.rect(cx + 1, headY - 6, 2, 3, BEAK);
  } else if (style === "murloc") {
    t.rect(cx - 1, headY - 7, 2, 5, WING);
    t.set(cx, headY - 8, ...CREST);
  } else if (style === "clockwork") {
    t.rect(cx - 5, headY - 6, 3, 3, CREST);
    t.rect(cx + 2, headY - 6, 3, 3, CREST);
  } else if (style === "pug") {
    // Dark floppy ears from behind + red collar band around back of neck
    t.rect(cx - 7, headY - 3, 3, 4, WING);
    t.rect(cx + 4, headY - 3, 3, 4, WING);
    t.rect(cx - 5, headY + 4, 10, 2, CREST);
  } else if (style === "firelord") {
    const flicker = (frame % 2 === 0) ? 0 : 1;
    t.rect(cx - 4, headY - 6 - flicker, 8, 4, BODY);
    t.rect(cx - 2, headY - 8 - flicker, 4, 4, CREST);
    t.rect(cx - 1, headY - 8 - flicker, 2, 2, BELLY);
  }

  t.outline(OUTLINE);
  return t;
}

// Row 13: dance — unique species-specific 4-frame dance choreography for all 15 companions (#368)
function drawPetDanceFrame(speciesId, pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const EYE = hex(pal.eye);
  const WHITE = hex("#ffffff");
  const BLUSH = hex("#ff8ca6", 190);
  const style = speciesId || pal.style;

  // Per-species rhythmic body & head choreography across frames 0..3
  let shiftX = 0;
  let bobY = 0;
  let leftArmY = 0;
  let rightArmY = 0;
  let leftFootY = 0;
  let rightFootY = 0;

  if (style === "gryphon") {
    // Wing-flap & proud high-stepping strut
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    bobY = (frame === 1 || frame === 3) ? -2 : 0;
    leftArmY = (frame % 2 === 0) ? -4 : 1;
    rightArmY = (frame % 2 === 0) ? -4 : 1;
    leftFootY = frame === 1 ? -2 : 0;
    rightFootY = frame === 3 ? -2 : 0;
  } else if (style === "ram") {
    // Dun Morogh hoof-stomp & horned head-bob
    bobY = (frame === 1 || frame === 3) ? -2 : 1;
    leftFootY = frame === 0 ? -2 : 0;
    rightFootY = frame === 2 ? -2 : 0;
  } else if (style === "moonkin") {
    // Classic WoW Moonkin belly-jiggle & alternating arm-wave!
    shiftX = frame === 0 ? -2 : (frame === 2 ? 2 : 0);
    bobY = (frame === 1 || frame === 3) ? -2 : 1;
    leftArmY = (frame < 2) ? -4 : 1;
    rightArmY = (frame >= 2) ? -4 : 1;
    leftFootY = frame === 1 ? -2 : 0;
    rightFootY = frame === 3 ? -2 : 0;
  } else if (style === "clockwork") {
    // Mechanical robot-pop & crisp alternating arm angles
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    bobY = (frame % 2 === 0) ? 0 : -2;
    leftArmY = (frame === 0 || frame === 3) ? -4 : 2;
    rightArmY = (frame === 1 || frame === 2) ? -4 : 2;
  } else if (style === "wolf") {
    // Playful paw-tap & tail-chase bounce
    shiftX = frame === 1 ? 2 : (frame === 3 ? -2 : 0);
    bobY = (frame % 2 === 1) ? -3 : 0;
    leftFootY = frame === 0 ? -2 : 0;
    rightFootY = frame === 2 ? -2 : 0;
  } else if (style === "wyvern") {
    // Swooping wing-sway & scorpion tail-whip groove
    shiftX = frame === 1 ? -2 : (frame === 3 ? 2 : 0);
    bobY = (frame === 1 || frame === 3) ? -2 : 0;
    leftArmY = frame === 1 ? -5 : -1;
    rightArmY = frame === 3 ? -5 : -1;
  } else if (style === "raptor") {
    // Springy bouncy head-bob & claw-shimmy
    bobY = frame === 0 ? 1 : (frame === 2 ? -3 : -1);
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    leftArmY = (frame % 2 === 0) ? -3 : 1;
    rightArmY = (frame % 2 === 1) ? -3 : 1;
  } else if (style === "duskbat") {
    // Flutter-hover & dramatic bat-cape flourish
    bobY = frame === 1 ? -4 : (frame === 3 ? -2 : -3);
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
  } else if (style === "galestrider") {
    // Whirlwind twirl & airy feather-hop
    bobY = (frame === 1 || frame === 2) ? -3 : -1;
    shiftX = frame === 1 ? 2 : (frame === 3 ? -2 : 0);
    leftArmY = (frame % 2 === 0) ? -4 : 0;
    rightArmY = (frame % 2 === 1) ? -4 : 0;
  } else if (style === "whelpling") {
    // Wing-beat bounce & cheerful flame-puff groove
    bobY = (frame === 1 || frame === 3) ? -3 : 0;
    leftArmY = (frame % 2 === 1) ? -4 : 0;
    rightArmY = (frame % 2 === 1) ? -4 : 0;
  } else if (style === "murloc") {
    // Iconic frantic mrglglgl waddle & wild overhead arm-flail!
    shiftX = frame === 0 ? -2 : (frame === 2 ? 2 : 0);
    bobY = (frame % 2 === 1) ? -3 : 0;
    leftArmY = (frame % 2 === 0) ? -5 : -2;
    rightArmY = (frame % 2 === 1) ? -5 : -2;
    leftFootY = frame === 0 ? -2 : 0;
    rightFootY = frame === 2 ? -2 : 0;
  } else if (style === "gnoll") {
    // Hyena-cackle stomp & hunch-boogie with tribal bone rattle!
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    bobY = (frame % 2 === 0) ? 1 : -2;
    leftFootY = frame === 1 ? -2 : 0;
    rightFootY = frame === 3 ? -2 : 0;
  } else if (style === "corehound") {
    // Molten Core twin-step lava stomp & fiery headbang!
    bobY = (frame === 0 || frame === 2) ? 1 : -2;
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    leftFootY = frame === 1 ? -2 : 0;
    rightFootY = frame === 3 ? -2 : 0;
  } else if (style === "onyxian") {
    // Regal obsidian wing-sweep & curling tail flourish
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    bobY = (frame === 1 || frame === 3) ? -2 : 0;
    leftArmY = frame === 1 ? -5 : -2;
    rightArmY = frame === 3 ? -5 : -2;
  } else if (style === "firelord") {
    // Blazing vortex spin & Sulfuras hammer-drop beat!
    bobY = (frame % 2 === 1) ? -2 : 0;
    shiftX = frame === 1 ? 1 : (frame === 3 ? -1 : 0);
  } else if (style === "pug") {
    // Joyful pug zoomies bounce & alternating paw-tippy-taps!
    shiftX = frame === 1 ? -1 : (frame === 3 ? 1 : 0);
    bobY = (frame % 2 === 1) ? -3 : 0;
    leftFootY = frame === 0 ? -2 : 0;
    rightFootY = frame === 2 ? -2 : 0;
  }

  const cx = 16 + shiftX;
  const baseY = (isAdult ? 19 : 20) + bobY;

  // Ground shadow (smaller when hovering/jumping)
  const shadowRx = bobY <= -3 ? (isAdult ? 6 : 5) : (isAdult ? 9 : 7);
  t.ellipse(16, 29, shadowRx, 2, [20, 16, 30, 85]);

  // 1. Dynamic dancing tail (back layer)
  const tailSwing = (frame === 0) ? -2 : (frame === 1 ? 0 : (frame === 2 ? 2 : 0));
  const danceSide = (style === "wyvern" && frame >= 2) || (style === "wolf" && (frame === 1 || frame === 2)) ? -1 : 1;
  drawFrontTail(t, pal, cx, baseY, style === "wyvern" || style === "wolf" ? 0 : tailSwing, { dir: danceSide, dance: true, frame });

  // 2. Species-specific Wings / Arms / Props (back/side layer)
  if (style === "duskbat") {
    if (frame === 0 || frame === 2) {
      // Dramatic Dracula bat-cape wrapped across torso!
      t.ellipse(cx, baseY + 2, isAdult ? 9 : 7.5, isAdult ? 6.5 : 5.5, WING);
      t.line(cx - 7, baseY - 2, cx + 7, baseY + 5, SHADE);
    } else {
      // Wide dramatic gothic bat-wing flourish!
      drawBatWing(t, cx - 5, baseY - 2, -1, true, WING, CREST);
      drawBatWing(t, cx + 5, baseY - 2, 1, true, WING, CREST);
    }
  } else if (style === "wyvern" || style === "whelpling" || style === "onyxian") {
    const wSpan = (style === "onyxian" || isAdult);
    drawBatWing(t, cx - 5, baseY + leftArmY, -1, wSpan, WING, style === "wyvern" ? CREST : SHADE);
    drawBatWing(t, cx + 5, baseY + rightArmY, 1, wSpan, WING, style === "wyvern" ? CREST : SHADE);
  } else if (style === "gryphon" || style === "galestrider") {
    drawFeatherWing(t, cx - 5, baseY + leftArmY, -1, isAdult, WING, style === "galestrider" ? BELLY : CREST);
    drawFeatherWing(t, cx + 5, baseY + rightArmY, 1, isAdult, WING, style === "galestrider" ? BELLY : CREST);
  } else if (style === "moonkin") {
    // Classic WoW Moonkin alternating arms-up groovy wave!
    t.ellipse(cx - 9, baseY + 1 + leftArmY, 3.5, 4.5, WING);
    t.ellipse(cx + 9, baseY + 1 + rightArmY, 3.5, 4.5, WING);
    // Starlight dance sparkles
    if (frame % 2 === 0) {
      t.rect(cx - 13, baseY - 7, 2, 2, hex("#fff59d"));
      t.rect(cx + 11, baseY - 5, 2, 2, hex("#b3e5fc"));
    } else {
      t.rect(cx - 11, baseY - 5, 2, 2, hex("#b3e5fc"));
      t.rect(cx + 12, baseY - 8, 2, 2, hex("#fff59d"));
    }
  } else if (style === "murloc") {
    // Wild overhead waving flippers!
    t.ellipse(cx - 9, baseY + leftArmY, 2.8, 3.5, BODY);
    t.ellipse(cx + 9, baseY + rightArmY, 2.8, 3.5, BODY);
    t.rect(cx - 10, baseY - 2 + leftArmY, 2, 2, WING);
    t.rect(cx + 9, baseY - 2 + rightArmY, 2, 2, WING);
    // Splashy water droplets flying off!
    const water = hex("#7de2ff");
    t.rect(cx - 12 + (frame % 2), baseY - 7, 2, 2, water);
    t.rect(cx + 11 - (frame % 2), baseY - 6, 2, 2, water);
  } else if (style === "clockwork") {
    // Stiff robotic 90-degree popping arms + brass spark!
    t.rect(cx - 10, baseY + leftArmY, 4, 2, SHADE);
    t.rect(cx - 10, baseY + leftArmY - 3, 2, 4, CREST);
    t.rect(cx + 6, baseY + rightArmY, 4, 2, SHADE);
    t.rect(cx + 8, baseY + rightArmY - 3, 2, 4, CREST);
    if (frame % 2 === 1) {
      t.rect(cx - 2, baseY - 12, 2, 2, hex("#fff59d"));
      t.rect(cx + 3, baseY - 11, 2, 2, hex("#7de2ff"));
    }
  } else if (style === "raptor") {
    // Little raptor claws shimmying up and down!
    t.rect(cx - 8, baseY + leftArmY, 3, 2, SHADE);
    t.rect(cx - 9, baseY + leftArmY + 1, 2, 2, CREST);
    t.rect(cx + 5, baseY + rightArmY, 3, 2, SHADE);
    t.rect(cx + 7, baseY + rightArmY + 1, 2, 2, CREST);
  }

  // 3. Legs / Feet (or molten vortex for Firelord)
  const footY = baseY + (isAdult ? 7 : 6);
  if (style === "firelord") {
    // Rapidly spinning molten lava vortex!
    const spin = (frame === 0) ? -2 : (frame === 1 ? 0 : (frame === 2 ? 2 : 0));
    t.ellipse(cx + spin, footY, isAdult ? 6 : 5, 2.5, BODY);
    t.ellipse(cx - spin, footY + 2, isAdult ? 4 : 3, 2, SHADE);
    t.rect(cx - 2 + spin, footY - 1, 4, 2, CREST);
    t.rect(cx - 1, footY + 1, 2, 2, BELLY);
  } else if (style === "murloc") {
    t.rect(cx - 6, footY + leftFootY, 5, 2, WING);
    t.rect(cx + 1, footY + rightFootY, 5, 2, WING);
  } else if (style === "gryphon" || style === "galestrider" || style === "raptor") {
    t.rect(cx - 5, footY + leftFootY, 3, 3, BEAK);
    t.rect(cx + 2, footY + rightFootY, 3, 3, BEAK);
  } else if (style === "ram") {
    t.rect(cx - 5, footY + leftFootY, 3, 3, SHADE);
    t.rect(cx + 2, footY + rightFootY, 3, 3, SHADE);
    // Snow stomp puff!
    if (frame === 0 || frame === 2) {
      const px = frame === 0 ? cx + 6 : cx - 8;
      t.rect(px, 26, 3, 2, WHITE);
    }
  } else if (style === "corehound") {
    t.rect(cx - 5, footY + leftFootY, 3, 3, SHADE);
    t.rect(cx + 2, footY + rightFootY, 3, 3, SHADE);
    // Fiery lava stomp sparks!
    const sparkX = (frame % 2 === 0) ? cx - 9 : cx + 7;
    t.rect(sparkX, 25, 2, 2, CREST);
    t.rect(sparkX + 1, 23, 1, 2, BELLY);
  } else {
    t.rect(cx - 5, footY + leftFootY, 3, 3, SHADE);
    t.rect(cx + 2, footY + rightFootY, 3, 3, SHADE);
  }

  // 4. Torso & Belly (extra jiggle width on Moonkin!)
  const bodyRx = (style === "moonkin" && frame % 2 === 0)
    ? (isAdult ? 9.5 : 8.0)
    : (isAdult ? 7.5 : 6.2);
  const bodyRy = isAdult ? 6.5 : 5.5;
  t.ellipse(cx, baseY + 1, bodyRx, bodyRy, SHADE);
  t.ellipse(cx, baseY, bodyRx - 0.8, bodyRy - 0.8, BODY);
  t.ellipse(cx, baseY + 1.5, bodyRx * 0.56, bodyRy * 0.62, BELLY);

  // Firelord glowing molten pauldrons & Sulfuras beat-drop hammer!
  if (style === "firelord") {
    const iron = hex("#383440");
    const bronze = hex("#c77b28");
    const pLiftL = (frame % 2 === 0) ? -2 : 0;
    const pLiftR = (frame % 2 === 1) ? -2 : 0;
    t.rect(cx - (isAdult ? 11 : 9), baseY - 3 + pLiftL, 4, 4, iron);
    t.rect(cx - (isAdult ? 10 : 8), baseY - 2 + pLiftL, 2, 2, bronze);
    t.rect(cx + (isAdult ? 7 : 5), baseY - 3 + pLiftR, 4, 4, iron);
    t.rect(cx + (isAdult ? 8 : 6), baseY - 2 + pLiftR, 2, 2, bronze);
    if (isAdult) {
      // Mini Sulfuras hammer swinging overhead on beats 1 & 3 and dropping on 0 & 2!
      const hUp = (frame === 1 || frame === 3);
      const hx = cx + 10;
      const hy = hUp ? baseY - 10 : baseY - 2;
      t.line(cx + 7, baseY, hx, hy + 2, bronze);
      t.rect(hx - 2, hy - 2, 5, 4, iron);
      t.rect(hx - 1, hy - 1, 3, 2, CREST);
      if (!hUp) {
        t.rect(hx - 3, hy + 2, 2, 2, BELLY);
      }
    }
  }

  // Gnoll tribal bone-rattle shaken to the beat!
  if (style === "gnoll") {
    const shakeY = (frame % 2 === 0) ? -4 : -1;
    t.line(cx + 6, baseY + 1, cx + 10, baseY + shakeY, hex("#8f5c30"));
    t.rect(cx + 9, baseY + shakeY - 2, 4, 3, WHITE);
    t.rect(cx + 10, baseY + shakeY - 3, 2, 1, BELLY);
  }

  // Perky Pug red collar & bouncing gold ID tag!
  if (style === "pug") {
    const colW = isAdult ? 10 : 8;
    t.rect(cx - Math.floor(colW / 2), baseY - 2, colW, 2, CREST);
    t.rect(cx - 1, baseY + (frame % 2 === 1 ? -1 : 0), 2, 2, BEAK);
  }

  // 5. Head (with species silhouette + joyful dancing expression!)
  const headBob = (style === "corehound" && (frame === 0 || frame === 2)) ? 2 : 0;
  const headY = baseY - (isAdult ? 6.5 : 5.5) + headBob;
  const headRx = isAdult ? 6.5 : 5.8;
  const headRy = isAdult ? 5.5 : 5.0;

  if (style === "gryphon") {
    t.ellipse(cx, headY + 2, headRx + 1, 3, BELLY);
    t.ellipse(cx, headY, headRx, headRy, WHITE);
    t.rect(cx - 7, headY - 6, 3, 3, WHITE);
    t.rect(cx + 4, headY - 6, 3, 3, WHITE);
    t.rect(cx - 1, headY - 6, 2, 1, WHITE);
  } else if (style === "moonkin") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY - 1, headRx * 0.75, headRy * 0.55, BELLY);
    t.line(cx - 4, headY - 5, cx - 8, headY - 9, CREST);
    t.line(cx + 4, headY - 5, cx + 8, headY - 9, CREST);
    if (isAdult) {
      t.rect(cx - 10, headY - 10, 2, 2, CREST);
      t.rect(cx + 8, headY - 10, 2, 2, CREST);
    }
  } else if (style === "ram") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx - 7, headY - 1, 2.5, 3, CREST);
    t.ellipse(cx + 7, headY - 1, 2.5, 3, CREST);
    t.rect(cx - 6, headY - 4, 3, 2, CREST);
    t.rect(cx + 3, headY - 4, 3, 2, CREST);
  } else if (style === "clockwork") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.rect(cx - 5, headY - 6, 3, 3, SHADE);
    t.rect(cx + 2, headY - 6, 3, 3, SHADE);
    t.rect(cx - 1, headY - 7, 2, 3, CREST);
  } else if (style === "wolf" || style === "gnoll") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY + 2, 3.8, 2.5, BELLY);
    t.rect(cx - 6, headY - 7, 3, 4, SHADE);
    t.rect(cx + 3, headY - 7, 3, 4, SHADE);
    t.rect(cx - 5, headY - 6, 1, 2, CREST);
    t.rect(cx + 4, headY - 6, 1, 2, CREST);
  } else if (style === "pug") {
    const earBounce = (frame % 2 === 1) ? -1 : 0;
    t.rect(cx - headRx - 1, headY - 3 + earBounce, 3, 4, WING);
    t.rect(cx + headRx - 2, headY - 3 + earBounce, 3, 4, WING);
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY - 2, headRx * 0.6, 2, BELLY);
    t.rect(cx - 2, headY - 3, 4, 1, SHADE);
    t.ellipse(cx, headY + 2, 3.2, 2.0, WING);
    t.rect(cx - 1, headY + 3, 2, 2, hex("#ff8aa8"));
    t.set(cx, headY + 3, ...hex("#ffb5c8"));
  } else if (style === "wyvern") {
    t.ellipse(cx, headY, headRx + 1.5, headRy + 1.5, CREST);
    t.ellipse(cx, headY, headRx - 0.5, headRy - 0.5, BODY);
    t.ellipse(cx, headY + 2, 3.5, 2.2, BELLY);
  } else if (style === "raptor") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    const fan = (frame % 2 === 0) ? 0 : -1;
    t.rect(cx - 3, headY - 8 + fan, 2, 4, CREST);
    t.rect(cx, headY - 9 + fan, 2, 5, WING);
    t.rect(cx + 3, headY - 8 + fan, 2, 4, CREST);
  } else if (style === "duskbat") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.rect(cx - 6, headY - 8, 3, 5, SHADE);
    t.rect(cx + 3, headY - 8, 3, 5, SHADE);
    t.rect(cx - 5, headY - 6, 1, 3, CREST);
    t.rect(cx + 4, headY - 6, 1, 3, CREST);
  } else if (style === "galestrider") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.ellipse(cx, headY + 1, headRx - 1.5, headRy - 1.5, BELLY);
    // Fluttering feathered wind-plume crest!
    const sway = (frame % 2 === 0) ? -1 : 1;
    t.rect(cx - 2 + sway, headY - 8, 4, 2, CREST);
    t.rect(cx - 1 + sway, headY - 10, 2, 2, WHITE);
    t.rect(cx - 4 + sway, headY - 7, 2, 2, WING);
    t.rect(cx + 2 + sway, headY - 7, 2, 2, WING);
  } else if (style === "whelpling" || style === "onyxian") {
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.rect(cx - 5, headY - 8, 2, 4, CREST);
    t.rect(cx + 3, headY - 8, 2, 4, CREST);
  } else if (style === "murloc") {
    t.ellipse(cx, headY, isAdult ? 8 : 7, isAdult ? 5.2 : 4.6, BODY);
    t.rect(cx - 1, headY - 8, 3, 4, CREST);
    t.rect(cx - 4, headY - 6, 2, 2, WING);
    t.rect(cx + 3, headY - 6, 2, 2, WING);
    t.rect(cx - 9, headY - 1, 2, 3, WING);
    t.rect(cx + 7, headY - 1, 2, 3, WING);
  } else if (style === "corehound") {
    // Blazing ember mane spiking during headbang!
    const flare = (frame % 2 === 1) ? -2 : 0;
    t.ellipse(cx, headY - 1, headRx + 2, headRy + 1, CREST);
    t.rect(cx - 4, headY - 8 + flare, 2, 3, BELLY);
    t.rect(cx + 2, headY - 8 + flare, 2, 3, BELLY);
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.rect(cx - 5, headY - 6, 2, 3, SHADE);
    t.rect(cx + 3, headY - 6, 2, 3, SHADE);
  } else if (style === "firelord") {
    const brow = hex("#383440");
    const fl = (frame % 2 === 0) ? 0 : 1;
    t.ellipse(cx, headY, headRx, headRy, BODY);
    t.rect(cx - 4, headY - 7 - fl, 8, 4, BODY);
    t.rect(cx - 2, headY - 9 - fl, 4, 5, CREST);
    t.rect(cx - 1, headY - 8 - fl, 2, 2, BELLY);
    t.rect(cx - 5, headY - 3, 4, 1, brow);
    t.rect(cx + 1, headY - 3, 4, 1, brow);
  }

  // Joyful dancing eyes (happy ^ ^ arcs on beat frames, bright sparkling eyes on off-beats)
  if (style === "firelord") {
    t.rect(cx - 3, headY, 2, 2, BELLY);
    t.rect(cx + 1, headY, 2, 2, BELLY);
  } else if (frame === 1 || frame === 3) {
    // Happy squinting ^ ^ arcs
    t.rect(cx - 4, headY - 1, 3, 1, EYE);
    t.set(cx - 5, headY, ...EYE);
    t.set(cx - 1, headY, ...EYE);
    t.rect(cx + 1, headY - 1, 3, 1, EYE);
    t.set(cx + 0, headY, ...EYE);
    t.set(cx + 4, headY, ...EYE);
  } else {
    t.rect(cx - 4, headY - 1, 2, 2, EYE);
    t.set(cx - 4, headY - 1, ...WHITE);
    t.rect(cx + 2, headY - 1, 2, 2, EYE);
    t.set(cx + 2, headY - 1, ...WHITE);
  }

  // Rosy cheeks + happy beak / open singing grin
  if (style !== "firelord" && style !== "clockwork") {
    t.rect(cx - 6, headY + 1, 2, 1, BLUSH);
    t.rect(cx + 4, headY + 1, 2, 1, BLUSH);
  }
  if (style === "gryphon" || style === "moonkin" || style === "galestrider") {
    t.rect(cx - 1, headY + 1, 2, 2, BEAK);
  } else if (style === "murloc") {
    // Wide singing "MRGLGLGL!" frog grin
    t.rect(cx - 3, headY + 1, 6, 2, hex("#c93038"));
    t.rect(cx - 2, headY + 1, 4, 1, WHITE);
  } else if (style === "whelpling") {
    t.rect(cx - 1, headY + 1, 2, 1, OUTLINE);
    // Cheerful little flame-puff on beat 1 & 3!
    if (frame === 1 || frame === 3) {
      t.ellipse(cx + 6, headY + 1, 2.5, 2, CREST);
      t.rect(cx + 6, headY, 2, 2, BELLY);
    }
  } else if (style !== "firelord") {
    t.rect(cx - 1, headY + 1, 2, 1, OUTLINE);
  }

  t.outline(OUTLINE);
  return t;
}

function drawPetDeathFrame(pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  const OUTLINE = hex("#1b1626");
  const BODY = hex(pal.body);
  const SHADE = hex(pal.shade);
  const BELLY = hex(pal.belly);
  const WING = hex(pal.wing);
  const CREST = hex(pal.crest);
  const BEAK = hex(pal.beak);
  const SHOCK = hex("#fff59d");
  const DUST = [205, 212, 220, 190];
  const WISP_OUT = [110, 212, 250, 215];
  const WISP_IN = [225, 250, 255, 245];
  const footColor = (pal.style === "gryphon" || pal.style === "galestrider" || pal.style === "raptor")
    ? BEAK
    : (pal.style === "murloc" ? WING : SHADE);
  const hasWing = (
    pal.style === "gryphon" || pal.style === "wyvern" || pal.style === "whelpling" ||
    pal.style === "onyxian" || pal.style === "duskbat" || pal.style === "galestrider" ||
    pal.style === "moonkin"
  );

  if (frame === 0) {
    // Frame 0: Startled side-profile recoil upward with wide shocked eye & exclamation marks
    const cx = 15;
    const baseY = 17;
    // Tail flared back
    t.ellipse(cx - 7, baseY + 1, 3.5, 2, SHADE);
    if (pal.style === "wolf" || pal.style === "fox" || pal.style === "gnoll") {
      t.ellipse(cx - 9, baseY, 2.5, 2, BELLY);
    }
    // Torso
    t.ellipse(cx, baseY + 2, isAdult ? 6.5 : 5.5, isAdult ? 5.5 : 4.8, BODY);
    t.ellipse(cx + 2, baseY + 3, isAdult ? 3.5 : 3, isAdult ? 3.5 : 3, BELLY);
    // Wings flared up in alarm
    if (hasWing) {
      t.ellipse(cx - 3, baseY - 1, 4.5, 2.5, WING);
      t.rect(cx - 6, baseY - 3, 3, 2, CREST);
    }
    // Legs lifted slightly off ground in a startled hop
    t.rect(cx - 3, baseY + 6, 2, 3, footColor);
    t.rect(cx + 2, baseY + 6, 2, 3, footColor);
    // Shocked side-profile head
    drawSideHead(t, pal, isAdult, cx + 2, baseY - 5, "shock");
    t.outline(OUTLINE);
    // Crisp shock marks
    t.rect(5, 4, 2, 4, SHOCK);
    t.rect(5, 9, 2, 2, SHOCK);
    t.rect(25, 5, 2, 3, SHOCK);
    t.rect(25, 9, 2, 2, SHOCK);
    return t;
  }

  if (frame === 1) {
    // Frame 1: Dramatic backward death-fall mid-air (tilting onto back, paws kicking up, dizzy stars!)
    const cx = 16;
    const baseY = 20;
    // Tail trailing down-right
    t.ellipse(cx + 8, baseY + 3, 3.5, 2, SHADE);
    // Tilted torso falling backward
    t.ellipse(cx + 1, baseY + 1, isAdult ? 7.2 : 6.2, isAdult ? 4.6 : 4.0, BODY);
    t.ellipse(cx + 3, baseY, isAdult ? 4.2 : 3.6, 2.6, BELLY);
    if (hasWing) {
      t.ellipse(cx - 1, baseY + 4, 4.5, 2.2, WING);
    }
    // Kicking legs flailing up to the right
    t.rect(cx + 5, baseY - 4, 2, 4, footColor);
    t.rect(cx + 7, baseY - 5, 2, 2, footColor);
    t.rect(cx + 8, baseY - 2, 2, 4, footColor);
    t.rect(cx + 10, baseY - 3, 2, 2, footColor);
    // Head tipping back-left with squint/woozy eye
    drawSideHead(t, pal, isAdult, cx - 5, baseY - 3, "dead");
    t.outline(OUTLINE);
    // Spinning dizzy stars overhead
    t.rect(7, 5, 2, 2, SHOCK);
    t.rect(14, 3, 2, 2, hex("#b3e5fc"));
    t.rect(21, 6, 2, 2, SHOCK);
    return t;
  }

  // Frames 2 & 3: True side-view lying flat on its back on the ground (belly up, paws in the air, X eye!)
  const pawLift = frame === 2 ? 0 : 1; // Frame 3 relaxes paws slightly by 1px
  // Soft ground shadow beneath the fallen companion
  t.ellipse(16, 29, isAdult ? 12 : 10, 2, [15, 18, 28, 125]);

  // Tail slumped flat along the ground on the right
  t.ellipse(25, 26, 3.5, 1.8, SHADE);
  if (pal.style === "wolf" || pal.style === "gnoll" || pal.style === "corehound") {
    t.ellipse(27, 26, 2, 1.5, CREST);
  }
  // Wing splayed flat behind back on the ground
  if (hasWing) {
    t.ellipse(17, 27, 5.5, 2.0, WING);
  }
  // Horizontal body resting flat on its back (belly facing UP!)
  t.ellipse(18, 24, isAdult ? 7.5 : 6.5, isAdult ? 4.2 : 3.6, BODY);
  t.ellipse(18, 22, isAdult ? 5.2 : 4.4, 2.1, BELLY);

  // Two cute little legs/paws sticking straight UP in the air from the belly!
  if (pal.style === "firelord") {
    // Flickering low ember wisps instead of feet
    t.rect(16, 17 + pawLift, 2, 4, CREST);
    t.rect(21, 18 + pawLift, 2, 3, BELLY);
  } else {
    t.rect(16, 16 + pawLift, 2, 5, footColor);
    t.rect(15, 15 + pawLift, 3, 2, footColor);
    t.rect(21, 17 + pawLift, 2, 4, footColor);
    t.rect(20, 16 + pawLift, 3, 2, footColor);
  }

  // Side-profile head resting flat on the ground on the left with crisp X eye
  drawSideHead(t, pal, isAdult, 9, 23, "dead");
  t.outline(OUTLINE);

  if (frame === 2) {
    // Impact dust puffs poofing out on both sides on landing
    t.ellipse(4, 27, 2.8, 1.8, DUST);
    t.ellipse(28, 27, 2.8, 1.8, DUST);
    t.rect(6, 23, 2, 2, DUST);
    t.rect(25, 23, 2, 2, DUST);
  } else {
    // Frame 3: Glowing cyan soul wisp drifting peacefully upward out of the companion's belly!
    t.ellipse(16, 7, 4.5, 4.5, [120, 218, 255, 105]);
    t.ellipse(16, 7, 3, 3.2, WISP_OUT);
    t.rect(15, 3, 2, 3, WISP_OUT);
    t.ellipse(16, 7, 1.5, 2, WISP_IN);
    t.rect(15, 11, 2, 2, [150, 230, 255, 165]);
    t.rect(10, 5, 1, 1, WISP_IN);
    t.rect(22, 5, 1, 1, WISP_IN);
  }
  return t;
}

function drawPetSpiritFrame(pal, isAdult, frame) {
  const t = new Canvas(32, 32);
  // Render shadow-free idle pose with zero baked vertical lift so tall sprites (e.g. Adult Firelord)
  // never clip at y=0 and Animator's "float" motion smoothly hovers sprite + worn hat together (#394).
  const src = drawPetFrame(pal, isAdult, 0, frame, { noShadow: true });

  // Locate lowest opaque row so we can fade feet into a wispy floating ghost tail
  let maxY = 0;
  for (let y = 0; y < 32; y++) {
    for (let x = 0; x < 32; x++) {
      if (src.get(x, y)[3] > 0 && y > maxY) maxY = y;
    }
  }
  const tailStart = Math.max(16, maxY - 5);

  const spiritPixels = new Canvas(32, 32);
  for (let y = 0; y < 32; y++) {
    const ny = y;
    const tailDepth = y >= tailStart ? (y - tailStart) / Math.max(1, maxY - tailStart + 1) : 0;
    const waveX = tailDepth > 0 ? Math.round(Math.sin((y * 0.85) + (frame * Math.PI * 0.5)) * (1.2 * tailDepth)) : 0;

    for (let x = 0; x < 32; x++) {
      const c = src.get(x, y);
      if (c[3] === 0) continue;
      // Gently taper bottom feet inward into an ethereal spirit tail
      let nx = x + waveX;
      if (tailDepth > 0.25) {
        const pull = (16 - x) * (tailDepth * 0.28);
        nx = Math.round(nx + pull);
      }
      if (nx < 0 || nx >= 32) continue;

      // Spectral luminance remap so EVERY species (even dark/red/fiery ones) reads as an ethereal WoW Spirit
      const lum = (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) / 255;
      let sr, sg, sb, sa;
      if (lum < 0.14) {
        sr = 46; sg = 102; sb = 138; sa = 225;
      } else if (lum < 0.30) {
        sr = 104; sg = 182; sb = 224; sa = 225;
      } else if (lum < 0.58) {
        sr = 166; sg = 230; sb = 252; sa = 232;
      } else {
        sr = 234; sg = 252; sb = 255; sa = 245;
      }
      if (tailDepth > 0) {
        sa = Math.max(55, Math.round(sa * (1.0 - tailDepth * 0.65)));
      }
      spiritPixels.set(nx, ny, sr, sg, sb, sa);
    }
  }

  // Soft 1px outer cyan spectral halo behind the spirit silhouette
  for (let y = 1; y < 31; y++) {
    for (let x = 1; x < 31; x++) {
      if (spiritPixels.get(x, y)[3] > 0) continue;
      const near =
        spiritPixels.get(x - 1, y)[3] > 120 ||
        spiritPixels.get(x + 1, y)[3] > 120 ||
        spiritPixels.get(x, y - 1)[3] > 120 ||
        spiritPixels.get(x, y + 1)[3] > 120;
      if (near) {
        t.set(x, y, 130, 224, 255, 72);
      }
    }
  }
  t.blit(spiritPixels, 0, 0);

  // Two tiny ethereal spirit motes drifting upward around the companion
  const m1y = 22 - ((frame * 4) % 14);
  const m2y = 18 - (((frame + 2) * 4) % 14);
  t.rect(5 + (frame % 2), m1y, 2, 2, [196, 244, 255, 200]);
  t.rect(25 - (frame % 2), m2y, 2, 2, [160, 232, 255, 185]);
  return t;
}

function buildSpeciesSheet(speciesId) {
  const pal = SPECIES_PALETTES[speciesId];
  const sheet = new Canvas(256, 1024);
  for (let row = 0; row < 8; row++) {
    for (let frame = 0; frame < 4; frame++) {
      // Baby in cols 0..3
      const baby = drawPetFrame(pal, false, row, frame);
      sheet.blit(baby, frame * 32, row * 32);
      // Adult in cols 4..7
      const adult = drawPetFrame(pal, true, row, frame);
      sheet.blit(adult, (frame + 4) * 32, row * 32);
    }
  }
  // Row 8: work_side, Row 9: walk_side, Row 10: sit_side, Row 11: fly_side, Row 12: idle_back, Row 13: dance, Row 14: death, Row 15: spirit
  // Rows 16..19: varied idle animations (idle_look, idle_stretch, idle_fidget, idle_groom, #395)
  for (let frame = 0; frame < 4; frame++) {
    sheet.blit(drawPetSideWorkFrame(pal, false, frame), frame * 32, 8 * 32);
    sheet.blit(drawPetSideWorkFrame(pal, true, frame), (frame + 4) * 32, 8 * 32);
    sheet.blit(drawPetSideWalkFrame(pal, false, frame), frame * 32, 9 * 32);
    sheet.blit(drawPetSideWalkFrame(pal, true, frame), (frame + 4) * 32, 9 * 32);
    sheet.blit(drawPetSideSitFrame(pal, false, frame), frame * 32, 10 * 32);
    sheet.blit(drawPetSideSitFrame(pal, true, frame), (frame + 4) * 32, 10 * 32);
    sheet.blit(drawPetSideFlyFrame(pal, false, frame), frame * 32, 11 * 32);
    sheet.blit(drawPetSideFlyFrame(pal, true, frame), (frame + 4) * 32, 11 * 32);
    sheet.blit(drawPetBackFrame(pal, false, frame), frame * 32, 12 * 32);
    sheet.blit(drawPetBackFrame(pal, true, frame), (frame + 4) * 32, 12 * 32);
    sheet.blit(drawPetDanceFrame(speciesId, pal, false, frame), frame * 32, 13 * 32);
    sheet.blit(drawPetDanceFrame(speciesId, pal, true, frame), (frame + 4) * 32, 13 * 32);
    sheet.blit(drawPetDeathFrame(pal, false, frame), frame * 32, 14 * 32);
    sheet.blit(drawPetDeathFrame(pal, true, frame), (frame + 4) * 32, 14 * 32);
    sheet.blit(drawPetSpiritFrame(pal, false, frame), frame * 32, 15 * 32);
    sheet.blit(drawPetSpiritFrame(pal, true, frame), (frame + 4) * 32, 15 * 32);
    for (let idleRow = 16; idleRow <= 19; idleRow++) {
      sheet.blit(drawPetFrame(pal, false, idleRow, frame), frame * 32, idleRow * 32);
      sheet.blit(drawPetFrame(pal, true, idleRow, frame), (frame + 4) * 32, idleRow * 32);
    }
  }
  return sheet;
}

// ---------------------------------------------------------------------------
// 6. Custom Heirloom AddOn Icon (64x64 TGA -> addons/Azerotchi/src/icon.tga)
// ---------------------------------------------------------------------------

function buildAddonIcon() {
  const c = new Canvas(64, 64);
  const OUTLINE = hex("#140f0c");
  const BG_DEEP = hex("#131824");
  const BG_MID = hex("#1d2638");
  const BRONZE_DEEP = hex("#6b4919");
  const BRONZE_DARK = hex("#8f6524");
  const BRONZE_MID = hex("#c7963b");
  const BRONZE_BRIGHT = hex("#f0cf7b");
  const LEATHER_DARK = hex("#221a15");
  const LEATHER_MID = hex("#342820");
  const GEM_MID = hex("#c93038");
  const GEM_BRIGHT = hex("#ff8878");
  const SKY_TOP = hex("#295894");
  const SKY_BOT = hex("#4c8cd1");
  const GRASS = hex("#3e8744");
  const EGG_BASE = hex("#f7ead0");
  const EGG_SHADE = hex("#d4b072");
  const EGG_HI = hex("#ffffff");
  const EGG_SPOT = hex("#9e6228");
  const SPARK = hex("#ffe866");

  // Warm midnight medallion backdrop with antique bronze outer frame
  for (let y = 0; y < 64; y++) {
    for (let x = 0; x < 64; x++) {
      const dx = (x - 31.5) / 31.5;
      const dy = (y - 31.5) / 31.5;
      const dist = Math.sqrt(dx * dx + dy * dy);
      if (x <= 1 || x >= 62 || y <= 1 || y >= 62) {
        c.set(x, y, ...OUTLINE);
      } else if (x === 2 || x === 61 || y === 2 || y === 61) {
        c.set(x, y, ...(x + y < 64 ? BRONZE_MID : BRONZE_DARK));
      } else {
        c.set(x, y, ...(dist < 0.72 ? BG_MID : BG_DEEP));
      }
    }
  }

  // Top forged bronze ring
  for (let y = 4; y <= 13; y++) {
    for (let x = 25; x <= 39; x++) {
      const dx = (x - 32) / 5.5;
      const dy = (y - 8.5) / 4.2;
      const d = dx * dx + dy * dy;
      if (d <= 1.0 && d >= 0.34) {
        const isEdge = d >= 0.8 || d <= 0.46;
        c.set(x, y, ...(isEdge ? OUTLINE : (y < 8 ? BRONZE_BRIGHT : BRONZE_MID)));
      }
    }
  }

  // Heirloom egg-shaped shell casing (cx=32, cy=36)
  for (let y = 11; y <= 60; y++) {
    const ny = (y - 36) / 24;
    if (Math.abs(ny) > 1.0) continue;
    const rx = 22.5 * (1 + ny * 0.14);
    for (let x = 6; x <= 58; x++) {
      const nx = (x - 32) / rx;
      const d = nx * nx + ny * ny;
      if (d > 1.0) continue;
      if (d > 0.91) {
        c.set(x, y, ...OUTLINE);
      } else if (d > 0.76) {
        const light = -nx * 0.55 - ny * 0.6;
        c.set(x, y, ...(light > 0.2 ? BRONZE_BRIGHT : (light > -0.25 ? BRONZE_MID : (light > -0.55 ? BRONZE_DARK : BRONZE_DEEP))));
      } else if (d > 0.71) {
        c.set(x, y, ...OUTLINE);
      } else {
        c.set(x, y, ...(ny < 0 ? LEATHER_MID : LEATHER_DARK));
      }
    }
  }

  // Crimson hearth gem collar
  c.rect(28, 10, 8, 5, OUTLINE);
  c.rect(29, 11, 6, 3, BRONZE_MID);
  c.rect(30, 11, 4, 3, GEM_MID);
  c.rect(31, 11, 2, 1, GEM_BRIGHT);

  // Scrying viewport frame cleanly inset inside the leather face (x: 20..44, y: 23..43)
  c.rect(19, 23, 26, 21, OUTLINE);
  c.rect(20, 24, 24, 19, BRONZE_DARK);
  c.rect(21, 25, 22, 17, OUTLINE);
  // Mini scenic sky + Elwynn meadow inside viewport
  for (let y = 26; y <= 36; y++) {
    c.rect(22, y, 20, 1, y < 31 ? SKY_TOP : SKY_BOT);
  }
  c.rect(22, 37, 20, 4, GRASS);

  // Glowing companion egg centered cleanly inside the inset viewport!
  for (let y = 27; y <= 39; y++) {
    const ny = (y - 33.5) / 6;
    const rx = 4.6 * (1 + ny * 0.22);
    for (let x = 26; x <= 38; x++) {
      const nx = (x - 32) / rx;
      const d = nx * nx + ny * ny;
      if (d <= 1.0) {
        if (d > 0.74) {
          c.set(x, y, ...OUTLINE);
        } else {
          const col = (nx > 0.35 || ny > 0.42) ? EGG_SHADE : (nx < -0.28 && ny < -0.15 ? EGG_HI : EGG_BASE);
          c.set(x, y, ...col);
        }
      }
    }
  }
  // Egg speckles + golden sparkles
  c.rect(30, 31, 2, 2, EGG_SPOT);
  c.rect(33, 35, 2, 2, EGG_SPOT);
  c.rect(24, 28, 2, 2, SPARK);
  c.rect(38, 29, 2, 2, SPARK);
  c.set(37, 27, ...EGG_HI);

  // Three iconic crimson care buttons along the bottom curve
  const btns = [[23, 50], [32, 52], [41, 50]];
  for (const [bx, by] of btns) {
    c.ellipse(bx, by, 3.6, 3.6, OUTLINE);
    c.ellipse(bx, by, 2.5, 2.5, GEM_MID);
    c.set(bx - 1, by - 1, ...GEM_BRIGHT);
  }

  return c;
}

// ---------------------------------------------------------------------------
// 7. Dedicated Wearable Milestone Cosmetics Atlas (128x512 -> 4x16 = 64 slots)
//    Cells 0..9 = 10 starter milestone & seasonal cosmetics (54 free slots!)
// ---------------------------------------------------------------------------

function buildCosmetics() {
  const sheet = new Canvas(128, 512);
  const OUTLINE = hex("#1b1626");

  const cell = (idx, drawFn) => {
    const col = idx % 4;
    const row = Math.floor(idx / 4);
    const tile = new Canvas(32, 32);
    drawFn(tile);
    tile.outline(OUTLINE);
    sheet.blit(tile, col * 32, row * 32);
  };

  // 0: winter_hat (Merrymaker — Feast of Winter Veil Santa hat)
  cell(0, (t) => {
    for (let i = 0; i < 12; i++) {
      const w = Math.max(2, Math.round(9 - i * 0.6));
      const shift = Math.round(i * 0.45);
      t.rect(15 - w + shift, 20 - i, w * 2, 1, i % 3 === 0 ? hex("#b82028") : hex("#d92b34"));
    }
    t.rect(11, 14, 3, 5, hex("#f0464e"));
    t.rect(13, 11, 3, 4, hex("#f0464e"));
    t.rect(22, 11, 4, 4, hex("#d92b34"));
    t.rect(24, 14, 3, 3, hex("#b82028"));
    t.ellipse(15, 22, 11, 3, hex("#e3ecf5"));
    t.rect(5, 20, 20, 3, hex("#ffffff"));
    t.rect(7, 23, 16, 1, hex("#c9d8e8"));
    t.ellipse(26, 17, 3, 3, hex("#ffffff"));
    t.rect(25, 16, 2, 2, hex("#eef5ff"));
  });

  // 1: laurel_wreath (All Grown Up — Golden Laurel Wreath)
  cell(1, (t) => {
    const GOLD = hex("#f0c243");
    const GOLD_HI = hex("#fff099");
    const LEAF = hex("#4db85c");
    const LEAF_HI = hex("#84e08a");
    // Open horseshoe wreath arc (hollow center!)
    for (let y = 11; y <= 23; y++) {
      for (let x = 5; x <= 27; x++) {
        const dx = (x - 16) / 10;
        const dy = (y - 18) / 6;
        const d = dx * dx + dy * dy;
        if (d <= 1.0 && d >= 0.48 && y <= 21) {
          t.set(x, y, ...(y < 16 ? GOLD_HI : GOLD));
        }
      }
    }
    // Laurel leaves alternating around the open wreath
    const spots = [[6, 17], [8, 13], [12, 11], [19, 11], [22, 13], [24, 17]];
    for (const [lx, ly] of spots) {
      t.rect(lx, ly, 3, 3, LEAF);
      t.set(lx, ly, ...LEAF_HI);
    }
    // Center golden crest gem
    t.rect(14, 10, 4, 3, GOLD);
    t.rect(15, 10, 2, 2, GOLD_HI);
  });

  // 2: champion_halo (Ding! 60 — Luminous Golden Champion's Halo)
  cell(2, (t) => {
    const HALO = hex("#ffd84d");
    const HALO_HI = hex("#fff9cc");
    const GLOW = hex("#f5a623");
    // Hollow golden halo ring!
    for (let y = 12; y <= 22; y++) {
      for (let x = 4; x <= 28; x++) {
        const dx = (x - 16) / 11;
        const dy = (y - 17) / 4.2;
        const d = dx * dx + dy * dy;
        if (d <= 1.0 && d >= 0.36) {
          t.set(x, y, ...(y < 16 ? HALO_HI : (d > 0.78 ? GLOW : HALO)));
        }
      }
    }
    // Tiny starlight sparkles
    t.rect(5, 10, 2, 2, HALO_HI);
    t.rect(25, 10, 2, 2, HALO_HI);
    t.rect(15, 8, 2, 2, hex("#ffffff"));
  });

  // 3: explorer_goggles (World Explorer — Brass Aviator Goggles)
  cell(3, (t) => {
    const STRAP = hex("#6e4422");
    const BRASS = hex("#d9a23b");
    const BRASS_HI = hex("#ffe082");
    const LENS = hex("#59c9ff");
    const LENS_HI = hex("#d6f6ff");
    t.rect(4, 16, 24, 4, STRAP);
    t.ellipse(11, 18, 5, 5, BRASS);
    t.ellipse(21, 18, 5, 5, BRASS);
    t.ellipse(11, 18, 3, 3, LENS);
    t.ellipse(21, 18, 3, 3, LENS);
    t.rect(9, 16, 2, 2, LENS_HI);
    t.rect(19, 16, 2, 2, LENS_HI);
    t.rect(14, 17, 4, 2, BRASS_HI);
  });

  // 4: adventurer_cap (Loremaster's Helper — Plumed Adventurer's Cap)
  cell(4, (t) => {
    const CAP_DARK = hex("#265937");
    const CAP_MID = hex("#38804e");
    const CAP_HI = hex("#59ad6e");
    const BAND = hex("#cfa03c");
    const PLUME = hex("#e63946");
    const PLUME_HI = hex("#ff8892");
    // Sweeping feathered red plume on right
    t.line(21, 16, 27, 8, PLUME);
    t.line(22, 16, 28, 9, PLUME);
    t.rect(25, 8, 3, 3, PLUME_HI);
    // Pointed ranger/adventurer cap
    for (let i = 0; i < 9; i++) {
      const w = Math.max(3, 10 - i);
      t.rect(15 - w, 20 - i, w * 2, 1, i % 3 === 0 ? CAP_DARK : CAP_MID);
    }
    t.rect(9, 15, 5, 3, CAP_HI);
    // Upturned brim & gold band
    t.rect(5, 20, 22, 3, CAP_DARK);
    t.rect(7, 19, 18, 2, BAND);
  });

  // 5: dungeon_crown (Dungeon Delver — Mini Conqueror's Crown)
  cell(5, (t) => {
    const GOLD_DARK = hex("#b8821d");
    const GOLD = hex("#f5c238");
    const GOLD_HI = hex("#fff2a6");
    const RUBY = hex("#e63244");
    const SAPPHIRE = hex("#3da5ff");
    t.rect(6, 17, 20, 7, GOLD_DARK);
    t.rect(7, 17, 18, 6, GOLD);
    // 3 royal crown peaks
    t.rect(6, 11, 4, 6, GOLD);
    t.rect(14, 8, 4, 9, GOLD);
    t.rect(22, 11, 4, 6, GOLD);
    t.rect(7, 11, 2, 4, GOLD_HI);
    t.rect(15, 9, 2, 6, GOLD_HI);
    t.rect(23, 11, 2, 4, GOLD_HI);
    // Gems along the band
    t.rect(15, 19, 2, 2, RUBY);
    t.rect(9, 19, 2, 2, SAPPHIRE);
    t.rect(21, 19, 2, 2, SAPPHIRE);
  });

  // 6: angler_hat (Salty Sidekick — Nat Pagle Angler Hat with Bobber)
  cell(6, (t) => {
    const HAT_DARK = hex("#9e7844");
    const HAT_MID = hex("#cca262");
    const HAT_HI = hex("#f0cf92");
    const BAND = hex("#326699");
    // Wide floppy sun brim
    t.ellipse(16, 21, 13, 3.5, HAT_DARK);
    t.ellipse(16, 20, 12, 2.5, HAT_MID);
    // Crown of hat
    t.rect(9, 12, 14, 8, HAT_MID);
    t.ellipse(16, 12, 7, 2, HAT_HI);
    t.rect(9, 17, 14, 2, BAND);
    // Tiny red-and-white fishing bobber tucked into the band!
    t.rect(20, 14, 3, 2, hex("#e63946"));
    t.rect(20, 16, 3, 2, hex("#ffffff"));
  });

  // 7: artisan_loupe (Master Artisan — Copper Headband & Jeweler's Loupe)
  cell(7, (t) => {
    const BAND = hex("#8c4e27");
    const COPPER = hex("#d97e3b");
    const BRASS = hex("#f0c451");
    const LENS = hex("#7ae6ff");
    const HI = hex("#ffffff");
    // Copper headband
    t.rect(5, 16, 22, 4, BAND);
    t.rect(6, 17, 20, 2, COPPER);
    // Swinging jeweler's magnifying lens perched on right side
    t.ellipse(20, 19, 5, 5, BRASS);
    t.ellipse(20, 19, 3, 3, LENS);
    t.rect(18, 17, 2, 2, HI);
    // Secondary tiny caliper lens on left
    t.ellipse(11, 18, 3, 3, COPPER);
    t.rect(10, 17, 2, 2, LENS);
  });

  // 8: kobold_candle (You No Take Candle! — Miner's Helm with Lit Candle)
  cell(8, (t) => {
    const IRON_DARK = hex("#454d5e");
    const IRON = hex("#6c788f");
    const IRON_HI = hex("#a3b1cc");
    const WAX = hex("#f7ebd2");
    const WAX_SH = hex("#d9c298");
    const FLAME = hex("#ff9626");
    const FLAME_HI = hex("#fff275");
    // Iron miner helmet dome
    t.ellipse(16, 21, 10, 5, IRON_DARK);
    t.ellipse(16, 20, 9, 4, IRON);
    t.rect(10, 18, 5, 2, IRON_HI);
    t.rect(5, 22, 22, 2, IRON_DARK);
    // Beeswax candle mounted on top + warm flickering flame!
    t.rect(14, 11, 4, 7, WAX);
    t.rect(17, 12, 1, 6, WAX_SH);
    t.ellipse(16, 8, 2.5, 3.2, FLAME);
    t.rect(15, 7, 2, 3, FLAME_HI);
    t.set(16, 8, ...hex("#ffffff"));
  });

  // 9: tavern_scarf (Hearth & Home — Cozy Crimson-and-Gold Knit Scarf)
  cell(9, (t) => {
    const RED_DARK = hex("#8f1d28");
    const RED = hex("#cc2b38");
    const GOLD = hex("#f5c242");
    // Warm knit collar wrapping around the neck
    t.ellipse(16, 15, 10, 3.5, RED_DARK);
    t.rect(7, 13, 18, 4, RED);
    t.rect(10, 13, 2, 4, GOLD);
    t.rect(16, 13, 2, 4, GOLD);
    t.rect(22, 13, 2, 4, GOLD);
    // Trailing scarf tail hanging down on right
    t.rect(18, 17, 5, 8, RED);
    t.rect(18, 20, 5, 2, GOLD);
    t.rect(18, 24, 5, 2, RED_DARK);
    // Little gold fringe tassels
    t.set(18, 26, ...GOLD);
    t.set(20, 26, ...GOLD);
    t.set(22, 26, ...GOLD);
  });

  // 10: elder_starlight (Seasoned Companion 50k XP — Epic Silver & Violet Starlight Crown)
  cell(10, (t) => {
    const OUT = hex("#1b1033");
    const SILV_DARK = hex("#7c72a6");
    const SILV = hex("#c8c2e8");
    const SILV_HI = hex("#f2f0ff");
    const VIO_DARK = hex("#6b21a8");
    const VIO = hex("#a855f7");
    const VIO_HI = hex("#e9d5ff");
    const STAR = hex("#fff59d");

    // Delicate silver circlet arc
    t.rect(8, 20, 16, 3, OUT);
    t.rect(9, 21, 14, 2, SILV_DARK);
    t.rect(10, 20, 12, 2, SILV);
    t.rect(12, 20, 8, 1, SILV_HI);

    // Sweeping crescent horns / starlight spires
    t.rect(7, 15, 3, 6, SILV_DARK);
    t.rect(8, 14, 2, 6, SILV);
    t.rect(22, 15, 3, 6, SILV_DARK);
    t.rect(22, 14, 2, 6, SILV);

    // Central radiant arcane amethyst gem
    t.rect(13, 13, 6, 7, OUT);
    t.rect(14, 14, 4, 5, VIO_DARK);
    t.rect(15, 14, 2, 4, VIO);
    t.set(15, 15, ...VIO_HI);

    // Floating twinkling starlight motes around the crown
    const stars = [[6, 10], [16, 8], [25, 10], [11, 12], [20, 12]];
    for (const [sx, sy] of stars) {
      t.set(sx, sy, ...STAR);
      t.set(sx - 1, sy, ...VIO_HI);
      t.set(sx + 1, sy, ...VIO_HI);
      t.set(sx, sy - 1, ...VIO_HI);
      t.set(sx, sy + 1, ...VIO_HI);
    }
  });

  // 11: legend_solar_crown (Living Legend 150k XP — Legendary Radiant Solar Diadem)
  cell(11, (t) => {
    const OUT = hex("#2e1204");
    const GOLD_DARK = hex("#b45309");
    const GOLD = hex("#f59e0b");
    const GOLD_HI = hex("#fde68a");
    const FLAME = hex("#ff6b00");
    const FLAME_HI = hex("#fff3b0");
    const RUBY = hex("#ff2a2a");

    // Ornate forged legendary base band
    t.rect(6, 20, 20, 4, OUT);
    t.rect(7, 21, 18, 2, GOLD_DARK);
    t.rect(8, 20, 16, 2, GOLD);
    t.rect(10, 20, 12, 1, GOLD_HI);

    // 5 flared solar crown spikes
    t.rect(7, 15, 3, 5, GOLD_DARK);
    t.rect(8, 14, 2, 6, GOLD);
    t.rect(11, 13, 3, 7, GOLD);
    t.rect(12, 12, 1, 7, GOLD_HI);
    t.rect(14, 10, 4, 10, GOLD);
    t.rect(15, 9, 2, 10, GOLD_HI);
    t.rect(18, 13, 3, 7, GOLD);
    t.rect(19, 12, 1, 7, GOLD_HI);
    t.rect(22, 15, 3, 5, GOLD_DARK);
    t.rect(22, 14, 2, 6, GOLD);

    // Glowing solar core gem
    t.rect(14, 16, 4, 4, OUT);
    t.rect(15, 17, 2, 2, RUBY);
    t.set(15, 17, ...FLAME_HI);

    // Floating legendary ember/sunburst halo sparks
    const embers = [[5, 11], [10, 8], [16, 5], [22, 8], [26, 11]];
    for (const [ex, ey] of embers) {
      t.set(ex, ey, ...FLAME_HI);
      t.set(ex - 1, ey, ...FLAME);
      t.set(ex + 1, ey, ...FLAME);
      t.set(ex, ey - 1, ...FLAME);
      t.set(ex, ey + 1, ...FLAME);
    }
  });

  // 12: paper_partyhat (Social Milestone — Iconic OSRS-style Royal Blue Christmas-cracker paper crown, #435)
  cell(12, (t) => {
    const DK = hex("#1d54b8");
    const MID = hex("#367ef5");
    const HI = hex("#7ab4ff");
    const CR = hex("#2664d4");
    t.rect(7, 17, 18, 5, MID);
    t.rect(7, 20, 18, 2, DK);
    t.rect(11, 17, 1, 5, CR);
    t.rect(20, 17, 1, 5, CR);
    // 4 sharp zigzag paper peaks
    t.rect(7, 14, 4, 3, MID); t.rect(7, 12, 2, 2, MID); t.set(7, 11, ...HI);
    t.rect(12, 14, 4, 3, MID); t.rect(13, 12, 2, 2, HI); t.set(13, 11, ...HI);
    t.rect(16, 14, 4, 3, MID); t.rect(17, 12, 2, 2, HI); t.set(18, 11, ...HI);
    t.rect(21, 14, 4, 3, MID); t.rect(23, 12, 2, 2, DK); t.set(24, 11, ...MID);
    t.rect(8, 17, 3, 2, HI);
    t.rect(13, 16, 2, 2, HI);
  });

  // 13: brewfest_hat (Social Milestone — Classic WoW green felt Brewfest Tyrolean hat with gold band & crimson feather, #435)
  cell(13, (t) => {
    const FELT_DK = hex("#1c4d2c");
    const FELT = hex("#2e7844");
    const FELT_HI = hex("#4ca362");
    const GOLD = hex("#f0b83a");
    const GOLD_HI = hex("#ffe88a");
    const FEATH_DK = hex("#a31f2c");
    const FEATH = hex("#e63946");
    const FEATH_HI = hex("#ff858d");
    t.rect(5, 19, 22, 3, FELT_DK);
    t.rect(6, 19, 20, 2, FELT);
    t.rect(9, 13, 14, 6, FELT);
    t.rect(10, 11, 12, 3, FELT_HI);
    t.rect(14, 11, 4, 2, FELT_DK);
    t.rect(9, 17, 14, 2, GOLD);
    t.rect(11, 17, 4, 1, GOLD_HI);
    t.rect(21, 13, 2, 4, FEATH_DK);
    t.rect(22, 10, 3, 4, FEATH);
    t.rect(23, 8, 3, 3, FEATH);
    t.set(24, 9, ...FEATH_HI);
    t.set(23, 11, ...FEATH_HI);
  });

  // 14: firelord_helm (Lord of the Flame — Forged Blackrock dark-iron & bronze horned Crown of the Firelord)
  cell(14, (t) => {
    const IRON_DK = hex("#2e2226");
    const IRON = hex("#4a383e");
    const BRONZE = hex("#c97b28");
    const MAGMA = hex("#ff6b1a");
    const GOLD = hex("#ffd24d");
    const CORE = hex("#fff59d");
    // Forged dark-iron & bronze brow band + dome
    t.rect(7, 17, 18, 5, IRON_DK);
    t.rect(8, 15, 16, 5, IRON);
    t.rect(7, 17, 18, 1, BRONZE);
    t.rect(7, 21, 18, 1, BRONZE);
    // Glowing magma runes on band + diamond fire-amber centerpiece gem & flame crest
    t.set(9, 19, ...MAGMA); t.set(11, 19, ...GOLD);
    t.set(20, 19, ...GOLD); t.set(22, 19, ...MAGMA);
    t.rect(14, 16, 4, 5, BRONZE);
    t.rect(15, 17, 2, 3, MAGMA);
    t.set(15, 18, ...CORE);
    t.rect(14, 12, 4, 4, MAGMA);
    t.rect(15, 10, 2, 4, GOLD);
    t.set(16, 10, ...CORE);
    // Swept curved molten-tipped Ragnaros horns
    t.rect(4, 16, 3, 3, IRON); t.rect(3, 13, 3, 3, BRONZE); t.rect(4, 10, 2, 3, MAGMA); t.set(5, 9, ...GOLD);
    t.rect(25, 16, 3, 3, IRON); t.rect(26, 13, 3, 3, BRONZE); t.rect(26, 10, 2, 3, MAGMA); t.set(26, 9, ...GOLD);
  });

  // -------------------------------------------------------------------------
  // Right-facing side-profile cosmetic variants (cells 32..43 = cell + 32, #356)
  // Drawn facing RIGHT; Animator flips UVs horizontally when self.facing == -1.
  // -------------------------------------------------------------------------

  // 32: winter_hat (side — Santa hat drooping backward to the left)
  cell(32, (t) => {
    for (let i = 0; i < 11; i++) {
      const w = Math.max(2, Math.round(7 - i * 0.45));
      const shift = -Math.round(i * 0.65);
      t.rect(16 - w + shift, 20 - i, w * 2, 1, i % 3 === 0 ? hex("#b82028") : hex("#d92b34"));
    }
    t.rect(14, 14, 4, 5, hex("#f0464e"));
    t.rect(6, 12, 4, 4, hex("#d92b34"));
    t.rect(5, 15, 3, 3, hex("#b82028"));
    t.ellipse(17, 22, 9, 3, hex("#e3ecf5"));
    t.rect(8, 20, 18, 3, hex("#ffffff"));
    t.rect(10, 23, 14, 1, hex("#c9d8e8"));
    t.ellipse(5, 18, 3, 3, hex("#ffffff"));
    t.rect(4, 17, 2, 2, hex("#eef5ff"));
  });

  // 33: laurel_wreath (side — angled golden laurel circlet wrapping back)
  cell(33, (t) => {
    const GOLD = hex("#f0c243");
    const GOLD_HI = hex("#fff099");
    const LEAF = hex("#4db85c");
    const LEAF_HI = hex("#84e08a");
    t.line(8, 21, 24, 15, GOLD);
    t.line(8, 20, 24, 14, GOLD_HI);
    t.line(9, 22, 23, 16, GOLD);
    const spots = [[8, 19], [12, 17], [16, 15], [20, 13], [23, 13]];
    for (const [lx, ly] of spots) {
      t.rect(lx, ly, 3, 3, LEAF);
      t.set(lx + 1, ly, ...LEAF_HI);
    }
    t.rect(22, 13, 3, 3, GOLD_HI);
  });

  // 34: champion_halo (side — slightly tilted luminous halo ring)
  cell(34, (t) => {
    const HALO = hex("#ffd84d");
    const HALO_HI = hex("#fff9cc");
    const GLOW = hex("#f5a623");
    for (let y = 13; y <= 21; y++) {
      for (let x = 6; x <= 26; x++) {
        const dx = (x - 16) / 9.5;
        const dy = (y - 17) / 3.5;
        const d = dx * dx + dy * dy;
        if (d <= 1.0 && d >= 0.38) {
          t.set(x, y, ...(y < 16 ? HALO_HI : (d > 0.78 ? GLOW : HALO)));
        }
      }
    }
    t.rect(7, 11, 2, 2, HALO_HI);
    t.rect(23, 10, 2, 2, hex("#ffffff"));
  });

  // 35: explorer_goggles (side — strap wrapping back + prominent front brass lens)
  cell(35, (t) => {
    const STRAP = hex("#6e4422");
    const BRASS = hex("#d9a23b");
    const BRASS_HI = hex("#ffe082");
    const LENS = hex("#59c9ff");
    const LENS_HI = hex("#d6f6ff");
    t.rect(6, 17, 16, 3, STRAP);
    t.rect(8, 17, 10, 1, hex("#8f5c30"));
    t.ellipse(21, 18, 5, 5, BRASS);
    t.ellipse(21, 18, 3, 3, LENS);
    t.rect(20, 16, 2, 2, LENS_HI);
    t.rect(24, 17, 2, 2, BRASS_HI);
  });

  // 36: adventurer_cap (side — pointed forward brim + sweeping red plume trailing left)
  cell(36, (t) => {
    const CAP_DARK = hex("#265937");
    const CAP_MID = hex("#38804e");
    const CAP_HI = hex("#59ad6e");
    const BAND = hex("#cfa03c");
    const PLUME = hex("#e63946");
    const PLUME_HI = hex("#ff8892");
    // Sweeping red plume trailing backward (left)
    t.line(12, 16, 4, 8, PLUME);
    t.line(11, 16, 3, 9, PLUME);
    t.rect(3, 8, 3, 3, PLUME_HI);
    for (let i = 0; i < 8; i++) {
      const w = Math.max(3, 8 - i);
      t.rect(16 - w, 20 - i, w * 2, 1, i % 3 === 0 ? CAP_DARK : CAP_MID);
    }
    t.rect(14, 15, 5, 3, CAP_HI);
    // Pointed forward brim jutting right
    t.rect(8, 20, 19, 3, CAP_DARK);
    t.rect(24, 21, 3, 2, CAP_MID);
    t.rect(9, 19, 15, 2, BAND);
  });

  // 37: dungeon_crown (side — royal crown in side profile with front ruby peak)
  cell(37, (t) => {
    const GOLD_DARK = hex("#b8821d");
    const GOLD = hex("#f5c238");
    const GOLD_HI = hex("#fff2a6");
    const RUBY = hex("#e63244");
    const SAPPHIRE = hex("#3da5ff");
    t.rect(8, 17, 16, 7, GOLD_DARK);
    t.rect(9, 17, 14, 6, GOLD);
    t.rect(8, 12, 3, 5, GOLD);
    t.rect(14, 10, 4, 7, GOLD);
    t.rect(20, 9, 4, 8, GOLD);
    t.rect(21, 10, 2, 5, GOLD_HI);
    t.rect(15, 11, 2, 4, GOLD_HI);
    t.rect(20, 19, 2, 2, RUBY);
    t.rect(13, 19, 2, 2, SAPPHIRE);
  });

  // 38: angler_hat (side — floppy wide brim + red/white bobber on side band)
  cell(38, (t) => {
    const HAT_DARK = hex("#9e7844");
    const HAT_MID = hex("#cca262");
    const HAT_HI = hex("#f0cf92");
    const BAND = hex("#326699");
    t.ellipse(16, 21, 12, 3, HAT_DARK);
    t.ellipse(16, 20, 11, 2.2, HAT_MID);
    t.rect(10, 12, 12, 8, HAT_MID);
    t.ellipse(16, 12, 6, 2, HAT_HI);
    t.rect(10, 17, 12, 2, BAND);
    t.rect(17, 14, 3, 2, hex("#e63946"));
    t.rect(17, 16, 3, 2, hex("#ffffff"));
  });

  // 39: artisan_loupe (side — copper strap + forward magnifying lens)
  cell(39, (t) => {
    const BAND = hex("#8c4e27");
    const COPPER = hex("#d97e3b");
    const BRASS = hex("#f0c451");
    const LENS = hex("#7ae6ff");
    const HI = hex("#ffffff");
    t.rect(6, 17, 16, 3, BAND);
    t.rect(7, 18, 14, 1, COPPER);
    t.ellipse(21, 18, 5, 5, BRASS);
    t.ellipse(21, 18, 3, 3, LENS);
    t.rect(20, 16, 2, 2, HI);
  });

  // 40: kobold_candle (side — miner's helmet with front brim + lit candle)
  cell(40, (t) => {
    const IRON_DARK = hex("#454d5e");
    const IRON = hex("#6c788f");
    const IRON_HI = hex("#a3b1cc");
    const WAX = hex("#f7ebd2");
    const WAX_SH = hex("#d9c298");
    const FLAME = hex("#ff9626");
    const FLAME_HI = hex("#fff275");
    t.ellipse(15, 21, 9, 5, IRON_DARK);
    t.ellipse(15, 20, 8, 4, IRON);
    t.rect(14, 18, 5, 2, IRON_HI);
    t.rect(7, 22, 20, 2, IRON_DARK); // forward miner visor brim
    t.rect(15, 11, 4, 7, WAX);
    t.rect(15, 12, 1, 6, WAX_SH);
    t.ellipse(17, 8, 2.5, 3.2, FLAME);
    t.rect(16, 7, 2, 3, FLAME_HI);
    t.set(17, 8, ...hex("#ffffff"));
  });

  // 41: tavern_scarf (side — knit collar with scarf tail fluttering backward to the left)
  cell(41, (t) => {
    const RED_DARK = hex("#8f1d28");
    const RED = hex("#cc2b38");
    const GOLD = hex("#f5c242");
    t.ellipse(17, 16, 8, 3, RED_DARK);
    t.rect(10, 14, 14, 4, RED);
    t.rect(13, 14, 2, 4, GOLD);
    t.rect(19, 14, 2, 4, GOLD);
    // Fluttering scarf tail streaming backward (left)
    t.rect(5, 16, 7, 4, RED);
    t.rect(7, 16, 2, 4, GOLD);
    t.rect(3, 18, 4, 3, RED_DARK);
    t.set(2, 18, ...GOLD);
    t.set(2, 20, ...GOLD);
  });

  // 42: elder_starlight (side — silver circlet with front amethyst & trailing spires)
  cell(42, (t) => {
    const OUT = hex("#1b1033");
    const SILV_DARK = hex("#7c72a6");
    const SILV = hex("#c8c2e8");
    const SILV_HI = hex("#f2f0ff");
    const VIO_DARK = hex("#6b21a8");
    const VIO = hex("#a855f7");
    const VIO_HI = hex("#e9d5ff");
    const STAR = hex("#fff59d");
    t.rect(8, 20, 16, 3, OUT);
    t.rect(9, 21, 14, 2, SILV_DARK);
    t.rect(10, 20, 12, 2, SILV);
    t.rect(14, 20, 7, 1, SILV_HI);
    t.rect(9, 15, 3, 6, SILV_DARK);
    t.rect(10, 14, 2, 6, SILV);
    t.rect(19, 13, 5, 7, OUT);
    t.rect(20, 14, 3, 5, VIO_DARK);
    t.rect(21, 14, 2, 4, VIO);
    t.set(21, 15, ...VIO_HI);
    const stars = [[8, 10], [16, 9], [23, 10]];
    for (const [sx, sy] of stars) {
      t.set(sx, sy, ...STAR);
      t.set(sx - 1, sy, ...VIO_HI);
      t.set(sx + 1, sy, ...VIO_HI);
    }
  });

  // 43: legend_solar_crown (side — forged legendary solar diadem with front ruby & flared spikes)
  cell(43, (t) => {
    const OUT = hex("#2e1204");
    const GOLD_DARK = hex("#b45309");
    const GOLD = hex("#f59e0b");
    const GOLD_HI = hex("#fde68a");
    const FLAME = hex("#ff6b00");
    const FLAME_HI = hex("#fff3b0");
    const RUBY = hex("#ff2a2a");
    t.rect(7, 20, 18, 4, OUT);
    t.rect(8, 21, 16, 2, GOLD_DARK);
    t.rect(9, 20, 14, 2, GOLD);
    t.rect(12, 20, 10, 1, GOLD_HI);
    t.rect(8, 15, 3, 5, GOLD_DARK);
    t.rect(9, 14, 2, 6, GOLD);
    t.rect(13, 12, 3, 8, GOLD);
    t.rect(14, 11, 2, 7, GOLD_HI);
    t.rect(19, 10, 4, 10, GOLD);
    t.rect(20, 9, 2, 9, GOLD_HI);
    t.rect(19, 16, 4, 4, OUT);
    t.rect(20, 17, 2, 2, RUBY);
    t.set(20, 17, ...FLAME_HI);
    const embers = [[7, 11], [14, 7], [22, 6]];
    for (const [ex, ey] of embers) {
      t.set(ex, ey, ...FLAME_HI);
      t.set(ex - 1, ey, ...FLAME);
      t.set(ex + 1, ey, ...FLAME);
    }
  });

  // ===== BACK-VIEW COSMETICS (Cells 44..55) for rotatable Wardrobe preview (#365) =====
  // 44: Winter Veil Santa Hat (Back — red cap drooping down with white pom-pom)
  cell(44, (t) => {
    const RED = hex("#d92b3a");
    const RED_DARK = hex("#991b24");
    const WHITE = hex("#f6f8fc");
    const WHITE_SH = hex("#d2d9e6");
    t.rect(7, 18, 18, 4, WHITE);
    t.rect(8, 21, 16, 1, WHITE_SH);
    t.rect(9, 13, 14, 5, RED);
    t.rect(11, 9, 10, 4, RED);
    t.rect(12, 12, 8, 5, RED_DARK);
    t.ellipse(16, 16, 2.8, 2.8, WHITE);
    t.set(16, 17, ...WHITE_SH);
  });

  // 45: Golden Laurel Wreath (Back — tied golden ribbon + leaf arc)
  cell(45, (t) => {
    const GOLD = hex("#f5c23b");
    const GOLD_DARK = hex("#b47e16");
    const RIBBON = hex("#d93838");
    t.rect(8, 17, 16, 3, GOLD_DARK);
    t.rect(9, 16, 14, 2, GOLD);
    t.rect(7, 13, 3, 4, GOLD);
    t.rect(22, 13, 3, 4, GOLD);
    t.rect(14, 18, 4, 3, RIBBON);
    t.rect(13, 21, 2, 3, RIBBON);
    t.rect(17, 21, 2, 3, RIBBON);
  });

  // 46: Champion's Halo (Back — hollow luminous ring)
  cell(46, (t) => {
    const HALO = hex("#fde047");
    const HALO_HI = hex("#fef9c3");
    const GLOW = hex("#f5a623");
    for (let y = 10; y <= 18; y++) {
      for (let x = 7; x <= 25; x++) {
        const dx = (x - 16) / 9.0;
        const dy = (y - 14) / 3.4;
        const d = dx * dx + dy * dy;
        if (d <= 1.0 && d >= 0.42) {
          t.set(x, y, ...(y < 13 ? HALO_HI : (d > 0.78 ? GLOW : HALO)));
        }
      }
    }
  });

  // 47: Explorer's Aviator Goggles (Back — leather strap & brass buckle)
  cell(47, (t) => {
    const LEATHER = hex("#6b4226");
    const LEATHER_DARK = hex("#472a16");
    const BRASS = hex("#d9a441");
    t.rect(6, 15, 20, 4, LEATHER);
    t.rect(6, 18, 20, 1, LEATHER_DARK);
    t.rect(14, 14, 4, 6, BRASS);
    t.rect(15, 16, 2, 2, LEATHER_DARK);
  });

  // 48: Plumed Adventurer's Cap (Back — green cap brim & feather plume)
  cell(48, (t) => {
    const GREEN = hex("#2e7d4f");
    const GREEN_DARK = hex("#1b5232");
    const BAND = hex("#c99738");
    const PLUME = hex("#e04848");
    t.rect(6, 18, 20, 3, GREEN_DARK);
    t.rect(9, 12, 14, 6, GREEN);
    t.rect(9, 17, 14, 2, BAND);
    t.rect(19, 6, 3, 8, PLUME);
    t.set(21, 5, ...PLUME);
  });

  // 49: Mini Conqueror's Crown (Back — golden crown back band)
  cell(49, (t) => {
    const GOLD = hex("#f5c23b");
    const GOLD_DARK = hex("#b47e16");
    const GOLD_HI = hex("#fde68a");
    t.rect(8, 17, 16, 5, GOLD_DARK);
    t.rect(9, 18, 14, 3, GOLD);
    t.rect(8, 12, 3, 6, GOLD);
    t.rect(14, 11, 4, 7, GOLD);
    t.rect(21, 12, 3, 6, GOLD);
    t.rect(15, 11, 2, 2, GOLD_HI);
  });

  // 50: Nat Pagle Angler Hat (Back — wide straw hat & crimson band)
  cell(50, (t) => {
    const STRAW = hex("#e0be78");
    const STRAW_SH = hex("#b58f48");
    const BAND = hex("#c93838");
    t.rect(5, 19, 22, 3, STRAW_SH);
    t.rect(6, 18, 20, 2, STRAW);
    t.rect(9, 12, 14, 6, STRAW);
    t.rect(9, 16, 14, 2, BAND);
  });

  // 51: Artisan's Magnifying Loupe (Back — leather headband & brass clasp)
  cell(51, (t) => {
    const STRAP = hex("#5c3a21");
    const BRASS = hex("#d9a441");
    t.rect(7, 15, 18, 3, STRAP);
    t.rect(14, 14, 4, 5, BRASS);
    t.rect(15, 15, 2, 3, STRAP);
  });

  // 52: Kobold Candle Helm (Back — glowing wax candle on back rim)
  cell(52, (t) => {
    const WAX = hex("#f5ebd6");
    const WAX_SH = hex("#d4c29e");
    const FLAME = hex("#ff9e1b");
    const FLAME_HI = hex("#fff3a1");
    t.rect(12, 12, 8, 10, WAX);
    t.rect(18, 12, 2, 10, WAX_SH);
    t.ellipse(16, 9, 2.5, 3.2, FLAME);
    t.ellipse(16, 10, 1.2, 1.8, FLAME_HI);
  });

  // 53: Cozy Tavern Scarf (Back — knit wrap with twin tasseled tails)
  cell(53, (t) => {
    const RED = hex("#c92a2a");
    const GOLD = hex("#f5c23b");
    t.rect(7, 13, 18, 5, RED);
    t.rect(10, 13, 3, 5, GOLD);
    t.rect(19, 13, 3, 5, GOLD);
    t.rect(11, 18, 4, 8, RED);
    t.rect(11, 21, 4, 2, GOLD);
    t.rect(17, 18, 4, 7, RED);
    t.rect(17, 21, 4, 2, GOLD);
  });

  // 54: Elder Starlight Halo (Back — silver-violet circlet with motes)
  cell(54, (t) => {
    const SILVER = hex("#c4b5fd");
    const VIOLET = hex("#7c3aed");
    const STAR = hex("#f5f3ff");
    t.rect(8, 17, 16, 4, VIOLET);
    t.rect(9, 18, 14, 2, SILVER);
    t.set(10, 12, ...STAR);
    t.set(16, 10, ...STAR);
    t.set(22, 12, ...STAR);
  });

  // 55: Living Legend's Solar Diadem (Back — golden crown band + flames)
  cell(55, (t) => {
    const GOLD_DARK = hex("#b45309");
    const GOLD = hex("#f59e0b");
    const GOLD_HI = hex("#fde68a");
    const FLAME = hex("#ff6b00");
    t.rect(7, 18, 18, 4, GOLD_DARK);
    t.rect(8, 18, 16, 2, GOLD);
    t.rect(9, 13, 3, 5, GOLD);
    t.rect(14, 11, 4, 7, GOLD_HI);
    t.rect(20, 13, 3, 5, GOLD);
    t.set(10, 10, ...FLAME);
    t.set(16, 8, ...FLAME);
    t.set(22, 10, ...FLAME);
  });

  // 56: paper_partyhat (Side — 3 zigzag paper crown peaks)
  cell(56, (t) => {
    const DK = hex("#1d54b8");
    const MID = hex("#367ef5");
    const HI = hex("#7ab4ff");
    t.rect(8, 17, 16, 5, MID);
    t.rect(8, 20, 16, 2, DK);
    t.rect(8, 14, 4, 3, DK); t.rect(9, 12, 2, 2, MID);
    t.rect(14, 14, 4, 3, MID); t.rect(15, 11, 2, 3, HI);
    t.rect(20, 14, 4, 3, MID); t.rect(21, 12, 2, 2, HI);
  });

  // 57: brewfest_hat (Side — green Tyrolean hat with swept-back red feather)
  cell(57, (t) => {
    const FELT_DK = hex("#1c4d2c");
    const FELT = hex("#2e7844");
    const FELT_HI = hex("#4ca362");
    const GOLD = hex("#f0b83a");
    const FEATH_DK = hex("#a31f2c");
    const FEATH = hex("#e63946");
    const FEATH_HI = hex("#ff858d");
    t.rect(6, 19, 20, 3, FELT_DK);
    t.rect(7, 19, 18, 2, FELT);
    t.rect(9, 13, 13, 6, FELT);
    t.rect(10, 11, 10, 2, FELT_HI);
    t.rect(9, 17, 13, 2, GOLD);
    t.rect(11, 13, 2, 4, FEATH_DK);
    t.rect(9, 10, 3, 4, FEATH);
    t.rect(7, 8, 3, 3, FEATH);
    t.set(8, 9, ...FEATH_HI);
  });

  // 58: paper_partyhat (Back — zigzag paper crown from behind)
  cell(58, (t) => {
    const DK = hex("#1d54b8");
    const MID = hex("#367ef5");
    const HI = hex("#7ab4ff");
    const CR = hex("#2664d4");
    t.rect(7, 17, 18, 5, MID);
    t.rect(7, 20, 18, 2, DK);
    t.rect(11, 17, 1, 5, CR);
    t.rect(20, 17, 1, 5, CR);
    t.rect(7, 14, 4, 3, MID); t.rect(7, 12, 2, 2, MID); t.set(7, 11, ...HI);
    t.rect(12, 14, 4, 3, MID); t.rect(13, 12, 2, 2, HI); t.set(13, 11, ...HI);
    t.rect(16, 14, 4, 3, MID); t.rect(17, 12, 2, 2, HI); t.set(18, 11, ...HI);
    t.rect(21, 14, 4, 3, MID); t.rect(23, 12, 2, 2, DK); t.set(24, 11, ...MID);
  });

  // 59: brewfest_hat (Back — green Tyrolean hat with crimson feather on left)
  cell(59, (t) => {
    const FELT_DK = hex("#1c4d2c");
    const FELT = hex("#2e7844");
    const GOLD = hex("#f0b83a");
    const FEATH_DK = hex("#a31f2c");
    const FEATH = hex("#e63946");
    t.rect(5, 19, 22, 3, FELT_DK);
    t.rect(6, 19, 20, 2, FELT);
    t.rect(9, 13, 14, 6, FELT);
    t.rect(10, 11, 12, 2, FELT_DK);
    t.rect(9, 17, 14, 2, GOLD);
    t.rect(7, 10, 3, 5, FEATH);
    t.rect(6, 8, 3, 3, FEATH_DK);
  });

  // 60: firelord_helm (Side — right-facing dark-iron & bronze Firelord crown with front fire gem & swept horn)
  cell(60, (t) => {
    const IRON_DK = hex("#2e2226");
    const IRON = hex("#4a383e");
    const BRONZE = hex("#c97b28");
    const MAGMA = hex("#ff6b1a");
    const GOLD = hex("#ffd24d");
    const CORE = hex("#fff59d");
    t.rect(8, 17, 16, 5, IRON_DK);
    t.rect(9, 15, 14, 5, IRON);
    t.rect(8, 17, 16, 1, BRONZE);
    t.rect(8, 21, 16, 1, BRONZE);
    t.set(12, 19, ...MAGMA); t.set(15, 19, ...GOLD);
    // Front fire-amber crest gem + flame
    t.rect(21, 16, 3, 5, BRONZE);
    t.rect(22, 17, 2, 3, MAGMA);
    t.rect(19, 12, 3, 4, MAGMA);
    t.rect(20, 10, 2, 3, GOLD);
    // Swept horn curving back-left & upward
    t.rect(9, 14, 4, 3, IRON);
    t.rect(7, 11, 3, 4, BRONZE);
    t.rect(8, 8, 2, 3, MAGMA);
    t.set(8, 7, ...CORE);
  });

  // 61: firelord_helm (Back — dark-iron & bronze magma-veined helm dome with symmetric swept horns)
  cell(61, (t) => {
    const IRON_DK = hex("#2e2226");
    const IRON = hex("#4a383e");
    const BRONZE = hex("#c97b28");
    const MAGMA = hex("#ff6b1a");
    const GOLD = hex("#ffd24d");
    t.rect(7, 17, 18, 5, IRON_DK);
    t.rect(8, 14, 16, 6, IRON);
    t.rect(7, 17, 18, 1, BRONZE);
    t.rect(7, 21, 18, 1, BRONZE);
    t.line(13, 15, 15, 20, MAGMA);
    t.line(18, 15, 16, 20, MAGMA);
    t.rect(15, 11, 2, 3, GOLD);
    t.rect(4, 16, 3, 3, IRON); t.rect(3, 13, 3, 3, BRONZE); t.rect(4, 10, 2, 3, MAGMA); t.set(5, 9, ...GOLD);
    t.rect(25, 16, 3, 3, IRON); t.rect(26, 13, 3, 3, BRONZE); t.rect(26, 10, 2, 3, MAGMA); t.set(26, 9, ...GOLD);
  });

  return sheet;
}

// ---------------------------------------------------------------------------
// Main Execution
// ---------------------------------------------------------------------------

const outputs = [];
const SRC_DIR = path.resolve(TEX_DIR, "..");
const SPECIES_DIR = path.resolve(TEX_DIR, "..", "Species");
function save(name, canvas) {
  const outPath = path.join(TEX_DIR, name);
  canvas.writeTGA(outPath);
  outputs.push({ name, canvas });
  console.log(`  Wrote ${path.relative(process.cwd(), outPath)} (${canvas.width}x${canvas.height})`);
}
function saveSpecies(id, canvas) {
  const spDir = path.join(SPECIES_DIR, id);
  fs.mkdirSync(spDir, { recursive: true });
  const outPath = path.join(spDir, "sprite.tga");
  canvas.writeTGA(outPath);
  outputs.push({ name: `pet_${id}.tga`, canvas });
  console.log(`  Wrote ${path.relative(process.cwd(), outPath)} (${canvas.width}x${canvas.height})`);
}

function loadTGACanvas(filePath, targetSize) {
  const buf = fs.readFileSync(filePath);
  const w = buf.readUInt16LE(12);
  const h = buf.readUInt16LE(14);
  const topDown = (buf[17] & 0x20) !== 0;
  const src = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    const sy = topDown ? y : (h - 1 - y);
    for (let x = 0; x < w; x++) {
      const s = 18 + (sy * w + x) * 4;
      const d = (y * w + x) * 4;
      src[d] = buf[s + 2];
      src[d + 1] = buf[s + 1];
      src[d + 2] = buf[s];
      src[d + 3] = buf[s + 3];
    }
  }
  const tw = targetSize || w;
  const th = targetSize || h;
  const out = new Canvas(tw, th);
  for (let y = 0; y < th; y++) {
    const sy = ((y + 0.5) * h) / th - 0.5;
    const y0 = Math.max(0, Math.floor(sy));
    const y1 = Math.min(h - 1, y0 + 1);
    const fy = sy - y0;
    for (let x = 0; x < tw; x++) {
      const sx = ((x + 0.5) * w) / tw - 0.5;
      const x0 = Math.max(0, Math.floor(sx));
      const x1 = Math.min(w - 1, x0 + 1);
      const fx = sx - x0;
      const i00 = (y0 * w + x0) * 4;
      const i10 = (y0 * w + x1) * 4;
      const i01 = (y1 * w + x0) * 4;
      const i11 = (y1 * w + x1) * 4;
      const sample = (ch) =>
        (src[i00 + ch] * (1 - fx) + src[i10 + ch] * fx) * (1 - fy) +
        (src[i01 + ch] * (1 - fx) + src[i11 + ch] * fx) * fy;
      const a = Math.round(sample(3));
      if (a > 0) {
        out.set(x, y, Math.round(sample(0)), Math.round(sample(1)), Math.round(sample(2)), a);
      }
    }
  }
  return out;
}

console.log("Generating Azerotchi pixel-art TGA textures...");
const bespokeShellsDir = path.join(__dirname, "shells");
const bespokeShellTga = path.join(TEX_DIR, "shell.tga");
const hasBespokeShells = (fs.existsSync(path.join(bespokeShellsDir, "bronze.jpg"))
  || fs.existsSync(path.join(bespokeShellsDir, "bronze.png")))
  && fs.existsSync(bespokeShellTga);
let shell;
if (hasBespokeShells) {
  console.log("  Preserving bespoke 3D shell*.tga textures (rebuild via addons/Azerotchi/art/process_shells.ps1)");
  shell = loadTGACanvas(bespokeShellTga, 256);
} else {
  shell = buildShell();
  save("shell.tga", shell);
}

const SHELL_FINISH_PALETTES = {
  stormwind: {
    BRONZE_DEEP: "#4a5870", BRONZE_DARK: "#6e809c", BRONZE_MID: "#a7bad4", BRONZE_BRIGHT: "#e2edf9",
    LEATHER_DEEP: "#121c33", LEATHER_MID: "#1a294a", LEATHER_LIGHT: "#233863", LEATHER_WARM: "#2e497d",
    IRON_DARK: "#192233", IRON_MID: "#2e3d57",
    GEM_DARK: "#15408a", GEM_MID: "#2b78e4", GEM_BRIGHT: "#90d0ff",
    RUNE_AMBER: "#a8dcff", RUNE_GLOW: "#4c94e0", SCREEN_BEVEL: "#3f5370",
    BTN_DEEP: "#0d2659", BTN_DARK: "#18428f", BTN_MID: "#2460c4", BTN_BRIGHT: "#4c90f0",
  },
  orgrimmar: {
    BRONZE_DEEP: "#262426", BRONZE_DARK: "#3d3a3d", BRONZE_MID: "#625e63", BRONZE_BRIGHT: "#918c94",
    LEATHER_DEEP: "#2b1111", LEATHER_MID: "#3d1818", LEATHER_LIGHT: "#522121", LEATHER_WARM: "#692a28",
    IRON_DARK: "#1c1818", IRON_MID: "#362c2c",
    GEM_DARK: "#7d1016", GEM_MID: "#d6242c", GEM_BRIGHT: "#ff8070",
    RUNE_AMBER: "#ff7654", RUNE_GLOW: "#c93a24", SCREEN_BEVEL: "#4a3434",
    BTN_DEEP: "#5c0d10", BTN_DARK: "#8c161b", BTN_MID: "#bf2329", BTN_BRIGHT: "#e8484c",
  },
  dalaran: {
    BRONZE_DEEP: "#6b5228", BRONZE_DARK: "#96743a", BRONZE_MID: "#cfb06b", BRONZE_BRIGHT: "#f7e6b2",
    LEATHER_DEEP: "#1d1230", LEATHER_MID: "#2b1b47", LEATHER_LIGHT: "#3a2561", LEATHER_WARM: "#4c327a",
    IRON_DARK: "#231836", IRON_MID: "#3c2a59",
    GEM_DARK: "#68249c", GEM_MID: "#b24cf0", GEM_BRIGHT: "#eba8ff",
    RUNE_AMBER: "#d896ff", RUNE_GLOW: "#9844d9", SCREEN_BEVEL: "#594078",
    BTN_DEEP: "#361459", BTN_DARK: "#54218a", BTN_MID: "#7732bf", BTN_BRIGHT: "#a65ceb",
  },
  emerald: {
    BRONZE_DEEP: "#4c5420", BRONZE_DARK: "#707a32", BRONZE_MID: "#a6ad50", BRONZE_BRIGHT: "#dce089",
    LEATHER_DEEP: "#102419", LEATHER_MID: "#173624", LEATHER_LIGHT: "#204a32", LEATHER_WARM: "#2b6142",
    IRON_DARK: "#16261d", IRON_MID: "#274233",
    GEM_DARK: "#146e38", GEM_MID: "#24b85e", GEM_BRIGHT: "#92ffb8",
    RUNE_AMBER: "#8effa8", RUNE_GLOW: "#34b862", SCREEN_BEVEL: "#345c42",
    BTN_DEEP: "#0c3d20", BTN_DARK: "#156335", BTN_MID: "#208f4c", BTN_BRIGHT: "#42bd70",
  },
};
if (!hasBespokeShells) {
  for (const [id, pal] of Object.entries(SHELL_FINISH_PALETTES)) {
    save(`shell_${id}.tga`, buildShell(pal));
  }
}

const backdrops = buildBackdrops();
save("backdrops.tga", backdrops);

const overlays = buildOverlays();
save("overlays.tga", overlays);

const cosmetics = buildCosmetics();
save("cosmetics.tga", cosmetics);

const eggs = buildEggs();
save("eggs.tga", eggs);

for (const id of Object.keys(SPECIES_PALETTES)) {
  saveSpecies(id, buildSpeciesSheet(id));
}

const addonIcon = buildAddonIcon();
const iconPath = path.join(SRC_DIR, "icon.tga");
addonIcon.writeTGA(iconPath);
console.log(`  Wrote ${path.relative(process.cwd(), iconPath)} (${addonIcon.width}x${addonIcon.height})`);

// Optional PNG contact sheet preview (for visual inspection / PR screenshots)
const previewIdx = process.argv.indexOf("--preview");
if (previewIdx !== -1 && process.argv[previewIdx + 1]) {
  const previewDir = process.argv[previewIdx + 1];
  fs.mkdirSync(previewDir, { recursive: true });
  shell.writePNG(path.join(previewDir, "preview-shell.png"));
  addonIcon.scaleNearest(4).writePNG(path.join(previewDir, "preview-icon.png"));
  backdrops.scaleNearest(2).writePNG(path.join(previewDir, "preview-backdrops.png"));
  overlays.scaleNearest(3).writePNG(path.join(previewDir, "preview-overlays.png"));
  cosmetics.scaleNearest(3).writePNG(path.join(previewDir, "preview-cosmetics.png"));
  eggs.scaleNearest(2).writePNG(path.join(previewDir, "preview-eggs.png"));
  const petSheets = {};
  for (const { name, canvas } of outputs) {
    if (name.startsWith("pet_")) {
      const id = name.replace("pet_", "").replace(".tga", "");
      petSheets[id] = canvas;
      canvas.scaleNearest(2).writePNG(path.join(previewDir, `preview-${name.replace(".tga", ".png")}`));
    }
  }

  // Composite showcase PNG: 4 live shells + all 5 species (baby/adult) + 6 eggs
  const crop = (src, sx, sy, w, h) => {
    const out = new Canvas(w, h);
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const c = src.get(sx + x, sy + y);
        if (c[3] > 0) out.set(x, y, ...c);
      }
    }
    return out;
  };

  const showcase = new Canvas(1088, 600);
  showcase.rect(0, 0, 1088, 600, hex("#141926"));

  const cards = [
    { bg: [0, 0], pet: "gryphon", adult: false, row: 1, frame: 1, ov: 9 },      // Forest + Baby Gryphon + Dungeon Clear crown
    { bg: [0, 1], pet: "ram", adult: true, row: 1, frame: 2, ov: 13 },          // Snow + Adult Snow Ram + Sparkle
    { bg: [2, 2], pet: "duskbat", adult: true, row: 0, frame: 1, ov: 6 },       // Spooky + Adult Duskbat + Music
    { bg: [2, 0], pet: "galestrider", adult: false, row: 1, frame: 1, ov: 17 }, // Sky + Baby Galestrider + Wind
  ];

  cards.forEach((card, i) => {
    const ox = 20 + i * 264;
    const oy = 18;
    // Draw shell
    showcase.blit(shell, ox, oy);
    // Draw recessed zone backdrop (120x94 inside screen x:68..188, y:80..174)
    const bgTile = crop(backdrops, card.bg[0] * 128 + 4, card.bg[1] * 128 + 16, 120, 94);
    showcase.blit(bgTile, ox + 68, oy + 80);
    // Draw pet sprite (32x32 -> 2x = 64x64)
    const col = (card.adult ? 4 : 0) + card.frame;
    const petSprite = crop(petSheets[card.pet], col * 32, card.row * 32, 32, 32).scaleNearest(2);
    showcase.blit(petSprite, ox + 90, oy + 104);
    // Draw reaction overlay (32x32)
    const ovTile = crop(overlays, (card.ov % 4) * 32, Math.floor(card.ov / 4) * 32, 32, 32);
    showcase.blit(ovTile, ox + 150, oy + 86);
  });

  // Divider
  showcase.rect(24, 294, 1040, 2, hex("#2b364d"));

  // Row 1 & Row 2: All 11 species (Baby + Adult side by side)
  const spOrder = [
    "gryphon", "ram", "moonkin", "clockwork", "wolf", "wyvern",
    "raptor", "duskbat", "galestrider", "whelpling", "murloc",
  ];
  spOrder.forEach((id, i) => {
    const rowIdx = i < 6 ? 0 : 1;
    const colIdx = i < 6 ? i : (i - 6);
    const bx = 28 + colIdx * 174;
    const by = 314 + rowIdx * 92;
    const baby = crop(petSheets[id], 0, 0, 32, 32).scaleNearest(2);
    const adult = crop(petSheets[id], 4 * 32, 0, 32, 32).scaleNearest(2);
    showcase.blit(baby, bx, by + 6);
    showcase.blit(adult, bx + 56, by);
  });

  // Bottom strip: All 12 Eggs (frame 3 sparkle)
  for (let r = 0; r < 12; r++) {
    const ex = 40 + r * 84;
    const eggTile = crop(eggs, 3 * 32, r * 32, 32, 32).scaleNearest(2);
    showcase.blit(eggTile, ex, 512);
  }

  showcase.writePNG(path.join(previewDir, "azerotchi-showcase.png"));
  console.log(`Wrote PNG previews to ${previewDir}`);
}
