#!/usr/bin/env node
/**
 * Procedural 32x32 pixel-art icon atlas generator for Azerotchi's achievement-only milestones (#451).
 * Outputs a 512x256 (16 cols x 8 rows = 128 cells of 32x32) 32-bit uncompressed BGRA TGA at:
 *   addons/Azerotchi/src/Textures/milestone_icons.tga
 *
 * Also supports rendering a labeled dark-backdrop gallery contact sheet:
 *   node addons/Azerotchi/art/generate_milestone_icons.mjs --gallery
 */

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const TEX_DIR = path.resolve(__dirname, "..", "src", "Textures");
const GALLERY_DIR = path.resolve(__dirname, "gallery");
fs.mkdirSync(TEX_DIR, { recursive: true });

export const MILESTONE_ATLAS_COLS = 16;
export const MILESTONE_ATLAS_ROWS = 8;
export const CELL_SIZE = 32;

// Minimal standalone Canvas matching generate_assets.mjs conventions
class Canvas {
  constructor(width, height) {
    this.width = width;
    this.height = height;
    this.data = new Uint8Array(width * height * 4);
  }
  set(x, y, r, g, b, a = 255) {
    const ix = Math.round(x);
    const iy = Math.round(y);
    if (ix < 0 || ix >= this.width || iy < 0 || iy >= this.height) return;
    const idx = (iy * this.width + ix) * 4;
    if (a === 0) {
      this.data[idx] = 0;
      this.data[idx + 1] = 0;
      this.data[idx + 2] = 0;
      this.data[idx + 3] = 0;
    } else if (a === 255) {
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
  px(x, y, c) {
    this.set(x, y, c[0], c[1], c[2], c[3] ?? 255);
  }
  rect(x, y, w, h, c) {
    const [r, g, b, a = 255] = c;
    for (let dy = 0; dy < h; dy++) {
      for (let dx = 0; dx < w; dx++) this.set(x + dx, y + dy, r, g, b, a);
    }
  }
  ellipse(cx, cy, rx, ry, c) {
    const [r, g, b, a = 255] = c;
    for (let y = Math.floor(cy - ry - 1); y <= Math.ceil(cy + ry + 1); y++) {
      for (let x = Math.floor(cx - rx - 1); x <= Math.ceil(cx + rx + 1); x++) {
        const nx = (x - cx) / rx;
        const ny = (y - cy) / ry;
        if (nx * nx + ny * ny <= 1.0) this.set(x, y, r, g, b, a);
      }
    }
  }
  ring(cx, cy, rx, ry, innerRatio, c) {
    const [r, g, b, a = 255] = c;
    const irx = rx * innerRatio;
    const iry = ry * innerRatio;
    for (let y = Math.floor(cy - ry - 1); y <= Math.ceil(cy + ry + 1); y++) {
      for (let x = Math.floor(cx - rx - 1); x <= Math.ceil(cx + rx + 1); x++) {
        const nx = (x - cx) / rx;
        const ny = (y - cy) / ry;
        const inx = (x - cx) / Math.max(0.1, irx);
        const iny = (y - cy) / Math.max(0.1, iry);
        if (nx * nx + ny * ny <= 1.0 && inx * inx + iny * iny >= 1.0) {
          this.set(x, y, r, g, b, a);
        }
      }
    }
  }
  line(x0, y0, x1, y1, c) {
    const [r, g, b, a = 255] = c;
    let dx = Math.abs(x1 - x0), dy = Math.abs(y1 - y0);
    let sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
    let err = dx - dy, x = x0, y = y0;
    while (true) {
      this.set(x, y, r, g, b, a);
      if (x === x1 && y === y1) break;
      const e2 = 2 * err;
      if (e2 > -dy) { err -= dy; x += sx; }
      if (e2 < dx) { err += dx; y += sy; }
    }
  }
  thickLine(x0, y0, x1, y1, c, r = 1) {
    const [cr, cg, cb, ca = 255] = c;
    let dx = Math.abs(x1 - x0), dy = Math.abs(y1 - y0);
    let sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
    let err = dx - dy, x = x0, y = y0;
    while (true) {
      for (let oy = -r; oy <= r; oy++) {
        for (let ox = -r; ox <= r; ox++) {
          if (ox * ox + oy * oy <= r * r + 0.3) this.set(x + ox, y + oy, cr, cg, cb, ca);
        }
      }
      if (x === x1 && y === y1) break;
      const e2 = 2 * err;
      if (e2 > -dy) { err -= dy; x += sx; }
      if (e2 < dx) { err += dx; y += sy; }
    }
  }
  tri(x0, y0, x1, y1, x2, y2, c) {
    const minX = Math.floor(Math.min(x0, x1, x2));
    const maxX = Math.ceil(Math.max(x0, x1, x2));
    const minY = Math.floor(Math.min(y0, y1, y2));
    const maxY = Math.ceil(Math.max(y0, y1, y2));
    const sign = (px, py, ax, ay, bx, by) => (px - bx) * (ay - by) - (ax - bx) * (py - by);
    for (let y = minY; y <= maxY; y++) {
      for (let x = minX; x <= maxX; x++) {
        const d1 = sign(x, y, x0, y0, x1, y1);
        const d2 = sign(x, y, x1, y1, x2, y2);
        const d3 = sign(x, y, x2, y2, x0, y0);
        const hasNeg = d1 < 0 || d2 < 0 || d3 < 0;
        const hasPos = d1 > 0 || d2 > 0 || d3 > 0;
        if (!(hasNeg && hasPos)) this.px(x, y, c);
      }
    }
  }
  outline(c = [22, 16, 14, 255]) {
    const pts = [];
    for (let y = 0; y < this.height; y++) {
      for (let x = 0; x < this.width; x++) {
        if (this.get(x, y)[3] === 0) {
          const n =
            (x > 0 && this.get(x - 1, y)[3] > 180) ||
            (x < this.width - 1 && this.get(x + 1, y)[3] > 180) ||
            (y > 0 && this.get(x, y - 1)[3] > 180) ||
            (y < this.height - 1 && this.get(x, y + 1)[3] > 180);
          if (n) pts.push([x, y]);
        }
      }
    }
    for (const [x, y] of pts) this.px(x, y, c);
  }
  blit(src, dx, dy) {
    for (let y = 0; y < src.height; y++) {
      for (let x = 0; x < src.width; x++) {
        const p = src.get(x, y);
        if (p[3] > 0) this.set(dx + x, dy + y, p[0], p[1], p[2], p[3]);
      }
    }
  }
  blitScaled(src, dx, dy, scale) {
    for (let y = 0; y < src.height; y++) {
      for (let x = 0; x < src.width; x++) {
        const p = src.get(x, y);
        if (p[3] > 0) this.rect(dx + x * scale, dy + y * scale, scale, scale, p);
      }
    }
  }
  writeTGA(filePath) {
    const header = Buffer.alloc(18, 0);
    header[2] = 2;
    header.writeUInt16LE(this.width, 12);
    header.writeUInt16LE(this.height, 14);
    header[16] = 32;
    header[17] = 0x08;
    const pixels = Buffer.alloc(this.width * this.height * 4);
    let p = 0;
    for (let y = this.height - 1; y >= 0; y--) {
      for (let x = 0; x < this.width; x++) {
        const idx = (y * this.width + x) * 4;
        pixels[p++] = this.data[idx + 2];
        pixels[p++] = this.data[idx + 1];
        pixels[p++] = this.data[idx];
        pixels[p++] = this.data[idx + 3];
      }
    }
    fs.writeFileSync(filePath, Buffer.concat([header, pixels]));
  }
  writePNG(filePath) {
    const crcTable = new Uint32Array(256);
    for (let i = 0; i < 256; i++) {
      let c = i;
      for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
      crcTable[i] = c >>> 0;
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
      const crc = Buffer.alloc(4);
      crc.writeUInt32BE(crc32(Buffer.concat([t, data])), 0);
      return Buffer.concat([len, t, data, crc]);
    };
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(this.width, 0);
    ihdr.writeUInt32BE(this.height, 4);
    ihdr[8] = 8;
    ihdr[9] = 6;
    const raw = Buffer.alloc((this.width * 4 + 1) * this.height);
    for (let y = 0; y < this.height; y++) {
      const rowStart = y * (this.width * 4 + 1);
      raw[rowStart] = 0;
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
    const out = Buffer.concat([
      sig,
      chunk("IHDR", ihdr),
      chunk("IDAT", zlib.deflateSync(raw)),
      chunk("IEND", Buffer.alloc(0)),
    ]);
    fs.writeFileSync(filePath, out);
  }
}

// Cohesive Azeroth pixel-art palette
const P = {
  ink:      [22, 16, 14],
  white:    [248, 245, 236],
  cream:    [234, 218, 184],
  parch:    [224, 198, 146],
  parchDk:  [178, 146, 98],
  goldHi:   [255, 232, 128],
  gold:     [238, 186, 62],
  goldDk:   [168, 118, 32],
  bronze:   [178, 118, 62],
  bronzeDk: [112, 68, 34],
  wood:     [146, 94, 52],
  woodDk:   [92, 56, 30],
  leather:  [124, 74, 42],
  leatherDk:[78, 44, 24],
  steelHi:  [222, 232, 242],
  steel:    [156, 170, 186],
  steelDk:  [88, 98, 112],
  iron:     [68, 72, 82],
  redHi:    [255, 112, 98],
  red:      [216, 54, 48],
  redDk:    [136, 26, 28],
  pinkHi:   [255, 178, 202],
  pink:     [236, 112, 148],
  orangeHi: [255, 188, 72],
  orange:   [242, 122, 34],
  greenHi:  [152, 242, 112],
  green:    [74, 188, 74],
  greenDk:  [38, 116, 48],
  cyanHi:   [182, 248, 255],
  cyan:     [82, 214, 238],
  cyanDk:   [38, 134, 168],
  blueHi:   [138, 194, 255],
  blue:     [58, 124, 224],
  blueDk:   [28, 62, 146],
  purpHi:   [214, 152, 255],
  purp:     [152, 78, 224],
  purpDk:   [86, 36, 142],
  grayHi:   [192, 196, 204],
  gray:     [128, 132, 142],
  grayDk:   [72, 76, 86],
  black:    [34, 30, 36],
};

// Reusable micro-motifs
function drawSparkle(c, cx, cy, col = P.goldHi) {
  c.px(cx, cy, P.white);
  c.px(cx - 1, cy, col); c.px(cx + 1, cy, col);
  c.px(cx, cy - 1, col); c.px(cx, cy + 1, col);
}

function drawHeart(c, cx, cy, r, fill = P.red, hi = P.redHi) {
  c.ellipse(cx - r * 0.55, cy - r * 0.3, r * 0.65, r * 0.65, fill);
  c.ellipse(cx + r * 0.55, cy - r * 0.3, r * 0.65, r * 0.65, fill);
  c.tri(cx - r * 1.15, cy - r * 0.1, cx + r * 1.15, cy - r * 0.1, cx, cy + r * 1.25, fill);
  c.px(cx - Math.round(r * 0.6), cy - Math.round(r * 0.45), hi);
}

function drawPaw(c, cx, cy, col = P.pink, hi = P.pinkHi) {
  c.ellipse(cx, cy + 3, 5, 4, col);
  c.ellipse(cx - 5, cy - 3, 2.2, 2.6, col);
  c.ellipse(cx - 1.8, cy - 5, 2.2, 2.6, col);
  c.ellipse(cx + 1.8, cy - 5, 2.2, 2.6, col);
  c.ellipse(cx + 5, cy - 3, 2.2, 2.6, col);
  c.px(cx - 1, cy + 2, hi);
}

function drawStar(c, cx, cy, rOut, rIn, col = P.gold, hi = P.goldHi) {
  for (let i = 0; i < 5; i++) {
    const a0 = -Math.PI / 2 + (i * 2 * Math.PI) / 5;
    const a1 = a0 + Math.PI / 5;
    const a2 = a0 - Math.PI / 5;
    c.tri(
      cx, cy,
      cx + Math.cos(a0) * rOut, cy + Math.sin(a0) * rOut,
      cx + Math.cos(a1) * rIn, cy + Math.sin(a1) * rIn,
      col
    );
    c.tri(
      cx, cy,
      cx + Math.cos(a0) * rOut, cy + Math.sin(a0) * rOut,
      cx + Math.cos(a2) * rIn, cy + Math.sin(a2) * rIn,
      col
    );
  }
  c.ellipse(cx, cy, rIn * 0.85, rIn * 0.85, col);
  c.ellipse(cx - 1, cy - 1, rIn * 0.45, rIn * 0.45, hi);
}

function drawFlame(c, cx, by, w, h) {
  c.ellipse(cx, by - h * 0.35, w * 0.5, h * 0.45, P.red);
  c.tri(cx - w * 0.45, by - h * 0.4, cx + w * 0.45, by - h * 0.4, cx, by - h, P.orange);
  c.ellipse(cx, by - h * 0.3, w * 0.36, h * 0.35, P.orange);
  c.tri(cx - w * 0.25, by - h * 0.32, cx + w * 0.25, by - h * 0.32, cx, by - h * 0.78, P.goldHi);
  c.ellipse(cx, by - h * 0.24, w * 0.2, h * 0.22, P.goldHi);
}

function drawCrown(c, cx, by, w, h, col = P.gold, hi = P.goldHi, dk = P.goldDk) {
  const x0 = Math.round(cx - w / 2);
  c.rect(x0, by - 4, w, 4, dk);
  c.rect(x0, by - 3, w, 2, col);
  c.tri(x0, by - 4, x0 + 4, by - 4, x0 + 1, by - h, col);
  c.tri(cx - 3, by - 4, cx + 3, by - 4, cx, by - h - 2, hi);
  c.tri(x0 + w - 4, by - 4, x0 + w, by - 4, x0 + w - 1, by - h, col);
  c.px(cx, by - 2, P.red);
}

function drawNote(c, x, y, col = P.gold) {
  c.ellipse(x, y, 2.5, 2, col);
  c.rect(x + 1, y - 9, 2, 9, col);
  c.rect(x + 2, y - 9, 4, 2, col);
  c.px(x - 1, y - 1, P.white);
}

// Ordered list of all 79 achievement-only milestones -> unique cell index 0..78
export const MILESTONE_ICON_ORDER = [
  // 0..4 Mischief & Travel starters
  ["personal_space", (c) => {
    // Stormcloud with angry brows + jagged lightning bolt
    c.ellipse(12, 12, 6, 5, P.gray);
    c.ellipse(19, 11, 6, 5, P.grayHi);
    c.ellipse(16, 14, 9, 5, P.grayDk);
    c.ellipse(16, 12, 8, 4, P.gray);
    // Angry eyebrows
    c.line(10, 11, 14, 13, P.redHi);
    c.line(22, 11, 18, 13, P.redHi);
    // Lightning bolt
    c.tri(15, 16, 19, 16, 13, 22, P.goldHi);
    c.tri(14, 21, 20, 21, 14, 28, P.gold);
  }],
  ["gravity_check", (c) => {
    // Plunging red/amber arrow with vertical speed lines
    c.line(8, 5, 8, 15, P.cyanHi);
    c.line(24, 6, 24, 16, P.cyanHi);
    c.line(11, 4, 11, 11, P.white);
    c.rect(13, 7, 6, 11, P.orange);
    c.rect(14, 7, 3, 11, P.orangeHi);
    c.tri(8, 17, 24, 17, 16, 28, P.red);
    c.tri(11, 18, 21, 18, 16, 25, P.orangeHi);
  }],
  ["spirit_healer", (c) => {
    // Ethereal Spirit Healer cyan wings + halo
    c.ring(16, 7, 6, 2.2, 0.5, P.cyanHi);
    // Left wing
    c.ellipse(9, 16, 5, 8, P.cyan);
    c.ellipse(8, 14, 3.5, 5.5, P.cyanHi);
    c.ellipse(7, 21, 3, 4, P.blueHi);
    // Right wing
    c.ellipse(23, 16, 5, 8, P.cyan);
    c.ellipse(24, 14, 3.5, 5.5, P.cyanHi);
    c.ellipse(25, 21, 3, 4, P.blueHi);
    // Center spirit silhouette
    c.ellipse(16, 16, 3.2, 6, P.white);
  }],
  ["are_we_there_yet", (c) => {
    // Brass pocket watch with tiny travel wing
    c.rect(14, 4, 4, 3, P.gold);
    c.ellipse(16, 17, 9, 9, P.goldDk);
    c.ellipse(16, 17, 8, 8, P.gold);
    c.ellipse(16, 17, 6.2, 6.2, P.cream);
    c.line(16, 17, 16, 12, P.ink);
    c.line(16, 17, 20, 18, P.red);
    c.px(16, 17, P.goldDk);
    // Tiny wing on right
    c.tri(24, 14, 29, 10, 26, 18, P.white);
    c.line(25, 15, 28, 13, P.cyanHi);
  }],
  ["second_breakfast", (c) => {
    // Overflowing double-stacked platter with steam
    c.ellipse(16, 25, 11, 3.5, P.steel);
    c.ellipse(16, 24, 9, 2.5, P.steelHi);
    c.ellipse(16, 20, 8, 4.5, P.bronze);
    c.ellipse(16, 19, 6.5, 3, P.orange);
    c.ellipse(16, 14, 6.5, 3.8, P.bronze);
    c.ellipse(15, 13, 4.5, 2.5, P.orangeHi);
    c.ellipse(16, 9, 2.5, 2, P.red);
    c.line(10, 6, 11, 10, P.white);
    c.line(22, 6, 21, 10, P.white);
  }],

  // 5..10 Care, Growth, Roaming, Travel, Social starters
  ["first_bite", (c) => {
    // Classic roasted drumstick
    c.thickLine(8, 23, 15, 17, P.cream, 1);
    c.ellipse(7, 24, 2.4, 2.4, P.white);
    c.ellipse(10, 25, 2.2, 2.2, P.white);
    c.ellipse(19, 13, 7, 6, P.bronze);
    c.ellipse(18, 12, 5.5, 4.5, P.orange);
    c.ellipse(16, 10, 2.5, 1.8, P.orangeHi);
  }],
  ["first_boop", (c) => {
    // Warm rosy pawprint + sparkle
    drawPaw(c, 16, 17, P.pink, P.pinkHi);
    drawSparkle(c, 25, 8, P.goldHi);
  }],
  ["first_hatch", (c) => {
    // Cracked eggshell with golden hatch light
    c.ellipse(16, 16, 8, 10, P.goldHi);
    c.ellipse(16, 19, 8.5, 7.5, P.cream);
    c.ellipse(16, 13, 7, 6.5, P.cream);
    // Zigzag crack glowing gold
    c.line(9, 15, 13, 18, P.gold);
    c.line(13, 18, 16, 14, P.goldHi);
    c.line(16, 14, 19, 18, P.goldHi);
    c.line(19, 18, 23, 15, P.gold);
    drawSparkle(c, 16, 6, P.goldHi);
  }],
  ["free_range", (c) => {
    // Open bronze cage door with tiny paw-tracks heading out
    c.rect(5, 7, 13, 18, P.bronzeDk);
    c.rect(7, 9, 9, 14, P.black);
    c.line(10, 9, 10, 23, P.bronze);
    c.line(13, 9, 13, 23, P.bronze);
    // Swung-open door
    c.rect(18, 8, 3, 16, P.gold);
    // Tiny green pawprints escaping right
    c.ellipse(24, 22, 2, 1.8, P.greenHi);
    c.ellipse(27, 17, 2, 1.8, P.greenHi);
  }],
  ["hearthbound", (c) => {
    // Classic glowing blue-swirl Hearthstone
    c.ellipse(16, 16, 9, 11, P.grayDk);
    c.ellipse(16, 16, 7.8, 9.8, P.grayHi);
    c.ellipse(16, 16, 6.2, 8.2, P.cream);
    c.ring(16, 16, 4.8, 5.8, 0.55, P.blue);
    c.ellipse(16, 16, 2.5, 3, P.cyanHi);
    c.px(16, 16, P.white);
  }],
  ["dance_partner", (c) => {
    // Twin golden musical notes
    drawNote(c, 10, 22, P.gold);
    drawNote(c, 19, 18, P.goldHi);
    c.line(12, 13, 21, 9, P.goldHi);
    c.line(12, 14, 21, 10, P.gold);
    drawSparkle(c, 8, 9, P.cyanHi);
    drawSparkle(c, 25, 22, P.pinkHi);
  }],

  // 11..21 Uncommon/Rare/Epic core milestones
  ["weather_watcher", (c) => {
    // 4-quadrant weather orb: sun, rain, snow, sand
    c.ellipse(16, 16, 11, 11, P.bronzeDk);
    c.ellipse(16, 16, 9.5, 9.5, P.blueDk);
    // Sun top-left
    c.ellipse(11, 11, 3.5, 3.5, P.goldHi);
    // Rain top-right
    c.line(19, 9, 18, 13, P.cyanHi);
    c.line(22, 10, 21, 14, P.cyan);
    // Snow bottom-left
    c.px(11, 21, P.white); c.px(10, 21, P.cyanHi); c.px(12, 21, P.cyanHi);
    c.px(11, 20, P.cyanHi); c.px(11, 22, P.cyanHi);
    // Sand bottom-right
    c.line(17, 20, 23, 19, P.parch);
    c.line(18, 22, 22, 22, P.gold);
  }],
  ["night_owl", (c) => {
    // Golden-eyed horned owl under a crescent moon
    c.ellipse(24, 8, 3.8, 3.8, P.goldHi);
    c.ellipse(25.8, 7, 3.2, 3.2, [0, 0, 0, 0]);
    // Owl body
    c.ellipse(15, 20, 7, 7.5, P.wood);
    c.ellipse(15, 21, 4.5, 5, P.parch);
    c.ellipse(15, 12, 6, 5, P.wood);
    // Ear tufts
    c.tri(9, 10, 12, 8, 9, 5, P.woodDk);
    c.tri(21, 10, 18, 8, 21, 5, P.woodDk);
    // Glowing golden eyes
    c.ellipse(12.5, 12, 2, 2, P.goldHi);
    c.ellipse(17.5, 12, 2, 2, P.goldHi);
    c.px(12.5, 12, P.ink); c.px(17.5, 12, P.ink);
    c.tri(14, 14, 16, 14, 15, 16, P.orange);
  }],
  ["toasty_hatch", (c) => {
    // Warm egg glowing over campfire embers
    c.rect(7, 24, 18, 3, P.woodDk);
    c.line(8, 24, 24, 27, P.wood);
    drawFlame(c, 10, 25, 8, 9);
    drawFlame(c, 22, 25, 8, 9);
    c.ellipse(16, 15, 6.5, 8.5, P.orangeHi);
    c.ellipse(16, 15, 5.5, 7.5, P.cream);
    c.ellipse(14, 13, 2, 3, P.goldHi);
    c.px(18, 17, P.orange); c.px(14, 19, P.orange);
  }],
  ["tavern_regular", (c) => {
    // Foaming oak tankard + wedge of cheese
    c.rect(6, 10, 11, 15, P.wood);
    c.rect(8, 10, 7, 15, P.bronze);
    c.rect(6, 13, 11, 2, P.steel);
    c.rect(6, 21, 11, 2, P.steel);
    c.ring(17, 17, 3.2, 4, 0.45, P.woodDk);
    c.ellipse(11, 9, 6, 3, P.white);
    c.ellipse(14, 10, 3, 2.2, P.cream);
    // Cheese wedge bottom right
    c.tri(17, 25, 27, 25, 25, 18, P.gold);
    c.tri(18, 25, 25, 25, 24, 20, P.goldHi);
    c.px(22, 23, P.goldDk);
  }],
  ["jack_of_all_trades", (c) => {
    // Tri-role emblem: shield (blue), sword (red), heal cross (green)
    // Shield left
    c.ellipse(10, 18, 5, 6.5, P.blue);
    c.ellipse(10, 18, 3.5, 5, P.blueHi);
    // Sword top-right
    c.thickLine(16, 14, 24, 6, P.steelHi, 1);
    c.line(14, 12, 18, 16, P.gold);
    c.line(13, 17, 16, 14, P.wood);
    // Green heal cross bottom-right
    c.rect(19, 17, 4, 10, P.green);
    c.rect(16, 20, 10, 4, P.green);
    c.rect(20, 18, 2, 8, P.greenHi);
    c.rect(17, 21, 8, 2, P.greenHi);
  }],
  ["boss_slayer", (c) => {
    // Horned boss skull pierced by glowing blade
    c.thickLine(6, 6, 26, 26, P.steelHi, 1);
    c.line(9, 13, 13, 9, P.gold);
    c.ellipse(16, 15, 7, 6.5, P.cream);
    c.rect(12, 20, 8, 4, P.cream);
    c.tri(8, 12, 11, 10, 6, 6, P.parchDk);
    c.tri(24, 12, 21, 10, 26, 6, P.parchDk);
    c.ellipse(13, 15, 2, 2, P.red);
    c.ellipse(19, 15, 2, 2, P.red);
    c.px(16, 18, P.ink);
  }],
  ["menagerie_keeper", (c) => {
    // Trio of colorful eggs in a woven straw nest
    c.ellipse(16, 23, 11, 4.5, P.wood);
    c.ellipse(16, 22, 10, 3.5, P.parchDk);
    // 3 eggs
    c.ellipse(10, 16, 4.2, 5.5, P.cyan);
    c.ellipse(9, 14, 1.5, 2, P.cyanHi);
    c.ellipse(22, 16, 4.2, 5.5, P.green);
    c.ellipse(21, 14, 1.5, 2, P.greenHi);
    c.ellipse(16, 14, 4.6, 6, P.gold);
    c.ellipse(15, 12, 1.8, 2.4, P.goldHi);
    c.ellipse(16, 24, 10, 2.5, P.bronze);
  }],
  ["master_of_arms", (c) => {
    // Crossed greatswords behind a gilded tower shield
    c.thickLine(6, 6, 26, 26, P.steelHi, 1);
    c.thickLine(26, 6, 6, 26, P.steel, 1);
    c.rect(10, 9, 12, 14, P.gold);
    c.tri(10, 23, 22, 23, 16, 28, P.gold);
    c.rect(12, 11, 8, 11, P.red);
    c.tri(12, 22, 20, 22, 16, 26, P.red);
    drawStar(c, 16, 16, 4, 1.8, P.goldHi, P.white);
  }],
  ["dungeon_master", (c) => {
    // Glowing wizard staff before stone dungeon archway
    c.ring(16, 19, 10, 11, 0.72, P.gray);
    c.rect(6, 19, 3, 9, P.grayDk);
    c.rect(23, 19, 3, 9, P.grayDk);
    c.thickLine(16, 10, 16, 28, P.wood, 1);
    c.ellipse(16, 8, 4.5, 4.5, P.cyanHi);
    c.ellipse(16, 8, 2.5, 2.5, P.white);
    drawSparkle(c, 10, 7, P.cyanHi);
    drawSparkle(c, 22, 9, P.goldHi);
  }],
  ["grand_angler", (c) => {
    // Crowned trophy fish on bronze plaque
    c.ellipse(16, 18, 10, 6.5, P.blue);
    c.ellipse(15, 17, 8, 4.5, P.cyan);
    c.tri(24, 18, 29, 12, 29, 24, P.blueHi);
    c.tri(14, 12, 20, 12, 17, 8, P.cyanHi);
    c.px(10, 16, P.white); c.px(9, 16, P.ink);
    drawCrown(c, 14, 12, 8, 6, P.gold, P.goldHi, P.goldDk);
  }],
  ["azeroths_finest", (c) => {
    // Twin golden level-60 stars with laurel wreath
    c.ring(16, 17, 10, 10, 0.78, P.green);
    c.ring(16, 17, 10, 10, 0.85, P.greenHi);
    drawStar(c, 11, 14, 5.5, 2.4, P.gold, P.goldHi);
    drawStar(c, 21, 14, 5.5, 2.4, P.gold, P.goldHi);
    c.rect(12, 23, 8, 3, P.red);
  }],

  // 22..26 Hidden & Legendary core milestones
  ["serial_booper", (c) => {
    // Rapid-fire triple-ring boop paw
    c.ring(16, 16, 11, 11, 0.86, P.goldHi);
    c.ring(16, 16, 8, 8, 0.84, P.pinkHi);
    drawPaw(c, 16, 17, P.pink, P.white);
  }],
  ["midnight_snack", (c) => {
    // Crescent moon over steaming midnight pie slice
    c.ellipse(22, 8, 4, 4, P.goldHi);
    c.ellipse(24, 7, 3.5, 3.5, P.blueDk);
    c.tri(6, 24, 24, 24, 15, 13, P.parch);
    c.tri(8, 23, 22, 23, 15, 15, P.purp);
    c.rect(6, 23, 18, 3, P.bronze);
    drawSparkle(c, 9, 9, P.cyanHi);
  }],
  ["frequent_flyer", (c) => {
    // Floating enchanted white-and-cyan feather
    c.thickLine(8, 25, 23, 7, P.cream, 1);
    c.ellipse(17, 14, 4, 9, P.white);
    c.ellipse(18, 13, 2.5, 6.5, P.cyanHi);
    c.line(8, 25, 23, 7, P.steel);
    c.line(6, 14, 11, 12, P.cyan);
    c.line(21, 22, 26, 20, P.cyan);
  }],
  ["the_insane", (c) => {
    // Purple-and-gold jester crown bursting with arcane stars
    c.rect(8, 21, 16, 4, P.gold);
    c.tri(8, 21, 14, 21, 6, 9, P.purp);
    c.tri(13, 21, 19, 21, 16, 6, P.red);
    c.tri(18, 21, 24, 21, 26, 9, P.purpHi);
    c.ellipse(6, 9, 2.2, 2.2, P.goldHi);
    c.ellipse(16, 6, 2.4, 2.4, P.goldHi);
    c.ellipse(26, 9, 2.2, 2.2, P.goldHi);
    drawSparkle(c, 11, 11, P.cyanHi);
    drawSparkle(c, 22, 12, P.goldHi);
  }],
  ["full_menagerie", (c) => {
    // Grand golden Menagerie crest with rainbow gem arc
    c.ellipse(16, 17, 10, 10, P.goldDk);
    c.ellipse(16, 17, 8.5, 8.5, P.gold);
    c.ellipse(16, 17, 6.5, 6.5, P.purpDk);
    drawCrown(c, 16, 10, 12, 6, P.gold, P.goldHi, P.goldDk);
    const gems = [P.red, P.orange, P.goldHi, P.greenHi, P.cyanHi, P.purpHi];
    for (let i = 0; i < gems.length; i++) {
      const a = Math.PI + (i / (gems.length - 1)) * Math.PI;
      c.ellipse(16 + Math.cos(a) * 5, 18 + Math.sin(a) * 4, 1.4, 1.4, gems[i]);
    }
    drawStar(c, 16, 19, 3.5, 1.5, P.goldHi, P.white);
  }],

  // 27..31 Leveling Ladder (10, 20, 30, 40, 50)
  ["ding_10", (c) => {
    // Sturdy leather adventurer's boot
    c.rect(10, 7, 8, 14, P.leather);
    c.rect(10, 7, 8, 3, P.parch);
    c.rect(10, 19, 15, 6, P.leather);
    c.ellipse(24, 22, 3, 3, P.leather);
    c.rect(9, 24, 18, 2, P.woodDk);
    c.rect(12, 11, 4, 2, P.gold);
  }],
  ["ding_20", (c) => {
    // Glowing brass traveler's lantern
    c.ring(16, 6, 3.5, 2.5, 0.5, P.gold);
    c.rect(11, 8, 10, 3, P.bronze);
    c.rect(10, 11, 12, 12, P.goldHi);
    c.ellipse(16, 17, 4, 4.5, P.white);
    c.line(10, 11, 10, 23, P.bronzeDk);
    c.line(22, 11, 22, 23, P.bronzeDk);
    c.rect(9, 23, 14, 3, P.bronzeDk);
  }],
  ["ding_30", (c) => {
    // Crossed steel sword & wooden buckler
    c.thickLine(24, 6, 8, 24, P.steelHi, 1);
    c.line(7, 20, 12, 25, P.gold);
    c.ellipse(17, 17, 8, 8, P.wood);
    c.ellipse(17, 17, 6.5, 6.5, P.bronze);
    c.ellipse(17, 17, 2.5, 2.5, P.steelHi);
  }],
  ["ding_40", (c) => {
    // Gilded horseshoe ("Saddle Up!")
    c.ring(16, 16, 9.5, 10, 0.62, P.gold);
    c.rect(12, 22, 8, 6, [0, 0, 0, 0]);
    c.ring(16, 16, 8.5, 9, 0.72, P.goldHi);
    c.rect(12, 21, 8, 7, [0, 0, 0, 0]);
    c.px(9, 14, P.goldDk); c.px(23, 14, P.goldDk);
    c.px(11, 9, P.goldDk); c.px(21, 9, P.goldDk);
    drawSparkle(c, 16, 15, P.white);
  }],
  ["ding_50", (c) => {
    // Royal realm banner ("Hero of the Realm")
    c.rect(7, 6, 18, 2, P.gold);
    c.rect(9, 8, 14, 15, P.blue);
    c.tri(9, 23, 23, 23, 16, 28, P.blue);
    c.rect(10, 8, 12, 14, P.blueHi);
    c.rect(11, 9, 10, 12, P.blue);
    drawStar(c, 16, 15, 5, 2.2, P.gold, P.goldHi);
  }],

  // 32..34 Questing Ladder
  ["quest_novice", (c) => {
    // Classic golden ! quest mark on parchment
    c.rect(7, 5, 18, 22, P.parch);
    c.rect(9, 7, 14, 18, P.cream);
    c.rect(14, 9, 4, 10, P.gold);
    c.rect(15, 9, 2, 10, P.goldHi);
    c.rect(14, 21, 4, 3, P.gold);
  }],
  ["quest_journeyman", (c) => {
    // Dual rolled quest scrolls with emerald ribbon
    c.rect(7, 8, 16, 7, P.parch);
    c.rect(7, 9, 16, 4, P.cream);
    c.rect(9, 16, 16, 7, P.parch);
    c.rect(9, 17, 16, 4, P.cream);
    c.rect(14, 7, 3, 18, P.green);
    c.rect(15, 7, 1, 18, P.greenHi);
  }],
  ["quest_master", (c) => {
    // Gilded Lore Chronicle tome with golden ! clasp
    c.rect(7, 5, 18, 22, P.purpDk);
    c.rect(9, 7, 14, 18, P.purp);
    c.rect(7, 5, 3, 22, P.gold);
    c.rect(15, 10, 3, 8, P.goldHi);
    c.rect(15, 20, 3, 3, P.goldHi);
    c.rect(23, 7, 2, 18, P.cream);
  }],

  // 35..36 Dungeon Ladder
  ["dungeon_first", (c) => {
    // Flaming dungeon wall torch
    c.rect(14, 14, 4, 13, P.wood);
    c.rect(12, 13, 8, 3, P.iron);
    drawFlame(c, 16, 14, 11, 11);
  }],
  ["dungeon_veteran", (c) => {
    // Ornate iron dungeon key
    c.ring(11, 12, 5.5, 5.5, 0.48, P.steel);
    c.ring(11, 12, 4.5, 4.5, 0.58, P.steelHi);
    c.thickLine(15, 16, 25, 26, P.steel, 1);
    c.line(21, 22, 24, 19, P.steelHi);
    c.line(23, 24, 26, 21, P.steelHi);
  }],

  // 37..38 Fishing Ladder
  ["fish_novice", (c) => {
    // Red-and-white fishing bobber on blue ripples
    c.ellipse(16, 14, 6, 6, P.white);
    c.rect(10, 8, 12, 6, P.red);
    c.ellipse(16, 12, 5.5, 4, P.red);
    c.rect(15, 4, 2, 5, P.gold);
    c.ellipse(16, 22, 10, 3, P.blue);
    c.ellipse(16, 22, 7, 1.8, P.cyanHi);
  }],
  ["fish_journeyman", (c) => {
    // Leaping silver trout on a curved line
    c.line(6, 24, 16, 7, P.wood);
    c.line(16, 7, 22, 14, P.white);
    c.ellipse(20, 19, 6, 4, P.steelHi);
    c.ellipse(19, 18, 4.5, 2.5, P.cyanHi);
    c.tri(25, 19, 29, 15, 29, 23, P.steel);
    c.px(16, 18, P.ink);
  }],

  // 39..42 Professions & Gathering Ladder
  ["craft_novice", (c) => {
    // Iron hammer on mini anvil
    c.rect(7, 20, 18, 6, P.iron);
    c.rect(10, 17, 12, 4, P.steel);
    c.thickLine(11, 15, 20, 7, P.wood, 1);
    c.rect(17, 5, 8, 5, P.steelHi);
  }],
  ["craft_expert", (c) => {
    // Brass gear + glowing emerald alchemy vial
    c.ring(12, 16, 7, 7, 0.45, P.gold);
    for (let i = 0; i < 6; i++) {
      const a = (i * Math.PI) / 3;
      c.ellipse(12 + Math.cos(a) * 7.5, 16 + Math.sin(a) * 7.5, 1.8, 1.8, P.goldHi);
    }
    c.rect(20, 8, 4, 5, P.cream);
    c.ellipse(22, 19, 5.5, 6, P.green);
    c.ellipse(21, 18, 3.5, 3.8, P.greenHi);
  }],
  ["gather_novice", (c) => {
    // Lush Peacebloom herb sprig
    c.thickLine(16, 26, 16, 11, P.greenDk, 1);
    c.ellipse(11, 19, 4.5, 2.5, P.green);
    c.ellipse(21, 17, 4.5, 2.5, P.greenHi);
    c.ellipse(16, 9, 4.5, 4.5, P.white);
    c.ellipse(16, 9, 2.2, 2.2, P.goldHi);
  }],
  ["gather_expert", (c) => {
    // Golden ore crystal + glowing lotus petals
    c.tri(8, 25, 16, 25, 11, 10, P.gold);
    c.tri(14, 25, 24, 25, 20, 8, P.goldHi);
    c.ellipse(11, 22, 4, 3, P.purpHi);
    c.ellipse(21, 22, 4, 3, P.purp);
    drawSparkle(c, 16, 7, P.white);
  }],

  // 43..48 Care Ladder (Nap, Snack, Boop)
  ["first_nap", (c) => {
    // Soft blue crescent moon + tiny Z
    c.ellipse(14, 16, 8, 8, P.blueHi);
    c.ellipse(18, 14, 6.5, 6.5, [0, 0, 0, 0]);
    c.line(21, 10, 25, 10, P.goldHi);
    c.line(25, 10, 21, 14, P.goldHi);
    c.line(21, 14, 25, 14, P.goldHi);
  }],
  ["nap_champion", (c) => {
    // Plush purple pillow + starry nightcap
    c.ellipse(16, 21, 10, 5.5, P.purp);
    c.ellipse(16, 20, 8, 4, P.purpHi);
    c.tri(10, 17, 22, 17, 23, 6, P.blue);
    c.ellipse(24, 7, 2.5, 2.5, P.white);
    drawSparkle(c, 10, 9, P.goldHi);
  }],
  ["snack_provider", (c) => {
    // Adventurer's ration pouch with bread & apple
    c.ellipse(16, 19, 9, 8, P.leather);
    c.rect(10, 11, 12, 4, P.leatherDk);
    c.rect(11, 12, 10, 2, P.gold);
    c.ellipse(12, 9, 4, 3.5, P.parch);
    c.ellipse(20, 10, 3.5, 3.5, P.red);
    c.px(20, 6, P.greenHi);
  }],
  ["snack_feast", (c) => {
    // Golden banquet turkey & wine goblet
    c.ellipse(15, 23, 11, 3.5, P.gold);
    c.ellipse(14, 17, 7.5, 5.5, P.bronze);
    c.ellipse(13, 15, 5.5, 3.5, P.orange);
    c.ellipse(22, 16, 2.5, 2.5, P.white);
    // Goblet
    c.rect(24, 11, 4, 5, P.goldHi);
    c.rect(25, 16, 2, 5, P.gold);
    c.rect(23, 21, 6, 2, P.gold);
  }],
  ["boop_buddy", (c) => {
    // Double hearts orbiting a cheerful paw
    drawPaw(c, 16, 18, P.gold, P.goldHi);
    drawHeart(c, 9, 9, 3.2, P.red, P.redHi);
    drawHeart(c, 23, 9, 3.2, P.pink, P.pinkHi);
  }],
  ["boop_legend", (c) => {
    // Winged crimson-gold heart emblem with crown
    c.tri(4, 12, 11, 15, 7, 22, P.goldHi);
    c.tri(28, 12, 21, 15, 25, 22, P.goldHi);
    drawHeart(c, 16, 17, 6.2, P.red, P.redHi);
    drawCrown(c, 16, 11, 10, 5, P.gold, P.goldHi, P.goldDk);
  }],

  // 49..57 Classic Dungeon & Raid Bosses
  ["boss_vancleef", (c) => {
    // Defias crimson bandana + crossed cutlasses
    c.thickLine(6, 24, 24, 6, P.steelHi, 1);
    c.thickLine(26, 24, 8, 6, P.steel, 1);
    c.tri(8, 12, 24, 12, 16, 23, P.red);
    c.tri(10, 13, 22, 13, 16, 20, P.redHi);
    c.rect(7, 11, 18, 3, P.redDk);
  }],
  ["boss_whitemane", (c) => {
    // Iconic Scarlet Crusade crimson & gold chapeau hat
    c.ellipse(16, 21, 11, 4.5, P.redDk);
    c.ellipse(16, 20, 10, 3.8, P.red);
    c.ellipse(16, 13, 6.5, 6, P.red);
    c.rect(10, 16, 12, 3, P.gold);
    c.rect(14, 10, 4, 9, P.goldHi);
    c.rect(12, 13, 8, 3, P.goldHi);
  }],
  ["boss_thermaplugg", (c) => {
    // Gnomeregan brass bomb with sputtering spark fuse
    c.ellipse(15, 19, 8.5, 8.5, P.iron);
    c.ellipse(13, 17, 5, 5, P.steel);
    c.rect(13, 9, 4, 3, P.gold);
    c.line(16, 9, 22, 6, P.parch);
    drawSparkle(c, 23, 6, P.orangeHi);
    c.px(25, 8, P.redHi);
  }],
  ["boss_thaurissan", (c) => {
    // Dark Iron fiery crown & obsidian scepter
    c.thickLine(16, 15, 16, 27, P.iron, 1);
    c.ellipse(16, 15, 3, 3, P.orangeHi);
    drawCrown(c, 16, 15, 16, 9, P.iron, P.steel, P.black);
    drawFlame(c, 16, 11, 8, 7);
  }],
  ["boss_rivendare", (c) => {
    // Glowing green Deathcharger runeblade & skull hilt
    c.thickLine(24, 6, 8, 22, P.greenHi, 1);
    c.line(24, 6, 8, 22, P.white);
    c.line(8, 17, 14, 23, P.iron);
    c.ellipse(11, 20, 3, 3, P.cream);
    c.px(10, 20, P.greenHi); c.px(12, 20, P.greenHi);
  }],
  ["boss_hakkar", (c) => {
    // Feathered blood-red Zul'Gurub Soulflayer mask
    c.tri(5, 8, 13, 14, 7, 19, P.green);
    c.tri(27, 8, 19, 14, 25, 19, P.green);
    c.ellipse(16, 17, 7, 9, P.red);
    c.ellipse(16, 17, 5, 7, P.redDk);
    c.ellipse(13, 15, 2, 1.5, P.goldHi);
    c.ellipse(19, 15, 2, 1.5, P.goldHi);
    c.tri(13, 21, 19, 21, 16, 26, P.cream);
  }],
  ["boss_nefarian", (c) => {
    // Obsidian dragon skull & black wing (Blackwing Lair)
    c.tri(4, 10, 14, 18, 6, 24, P.iron);
    c.tri(28, 10, 18, 18, 26, 24, P.iron);
    c.ellipse(16, 16, 6.5, 7, P.black);
    c.tri(10, 11, 13, 12, 8, 5, P.steel);
    c.tri(22, 11, 19, 12, 24, 5, P.steel);
    c.px(13, 16, P.orangeHi); c.px(19, 16, P.orangeHi);
  }],
  ["boss_cthun", (c) => {
    // Giant golden-crimson Eye of C'Thun with purple tentacles
    c.line(6, 24, 11, 19, P.purp);
    c.line(26, 24, 21, 19, P.purp);
    c.line(7, 8, 11, 13, P.purpHi);
    c.line(25, 8, 21, 13, P.purpHi);
    c.ellipse(16, 16, 10, 7.5, P.redDk);
    c.ellipse(16, 16, 8, 5.5, P.orangeHi);
    c.ellipse(16, 16, 4.5, 4.5, P.goldHi);
    c.rect(15, 12, 2, 8, P.ink);
  }],
  ["boss_kelthuzad", (c) => {
    // Frost-blue Lich crown & glowing phylactery (Naxxramas)
    drawCrown(c, 16, 13, 14, 8, P.cyan, P.cyanHi, P.blueDk);
    c.ellipse(16, 21, 7, 7, P.blueDk);
    c.ellipse(16, 21, 5, 5, P.cyan);
    c.ellipse(16, 21, 2.5, 2.5, P.white);
    drawSparkle(c, 7, 19, P.cyanHi);
    drawSparkle(c, 25, 19, P.cyanHi);
  }],

  // 58..62 Cozy, Travel, Social, Roaming mid-tier
  ["campfire_storyteller", (c) => {
    // Open storybook glowing beside warm campfire
    c.rect(5, 15, 10, 11, P.parch);
    c.rect(15, 15, 10, 11, P.cream);
    c.line(15, 15, 15, 26, P.wood);
    c.line(7, 18, 13, 18, P.woodDk);
    c.line(7, 21, 13, 21, P.woodDk);
    drawFlame(c, 22, 18, 10, 12);
  }],
  ["hearthstone_regular", (c) => {
    // Rune-ringed astral Hearthstone radiating warm light
    c.ring(16, 16, 11, 11, 0.85, P.goldHi);
    c.ellipse(16, 16, 7.5, 9, P.cream);
    c.ring(16, 16, 4.2, 5.2, 0.5, P.cyan);
    c.ellipse(16, 16, 2, 2.5, P.white);
    drawSparkle(c, 6, 7, P.cyanHi);
    drawSparkle(c, 26, 25, P.goldHi);
  }],
  ["sea_legs", (c) => {
    // Wooden ship's wheel with wave splash
    c.ring(16, 15, 8, 8, 0.68, P.wood);
    for (let i = 0; i < 8; i++) {
      const a = (i * Math.PI) / 4;
      c.line(16, 15, Math.round(16 + Math.cos(a) * 10), Math.round(15 + Math.sin(a) * 10), P.bronze);
    }
    c.ellipse(16, 15, 2.5, 2.5, P.gold);
    c.ellipse(16, 26, 11, 2.5, P.cyan);
  }],
  ["social_butterfly", (c) => {
    // Clinking tavern steins + music note
    c.rect(6, 13, 8, 12, P.gold);
    c.ellipse(10, 12, 4.5, 2.5, P.white);
    c.rect(17, 13, 8, 12, P.bronze);
    c.ellipse(21, 12, 4.5, 2.5, P.white);
    drawNote(c, 15, 11, P.pinkHi);
  }],
  ["roam_explorer", (c) => {
    // Rolled parchment map with dotted trail & red X
    c.rect(6, 7, 20, 18, P.parch);
    c.rect(8, 9, 16, 14, P.cream);
    c.px(10, 20, P.wood); c.px(13, 18, P.wood); c.px(16, 16, P.wood);
    c.line(19, 11, 23, 15, P.red);
    c.line(23, 11, 19, 15, P.red);
  }],

  // 63..72 Hidden 1-60 Surprises
  ["bouncy_companion", (c) => {
    // Springy bounce arc with cheerful paw
    c.ring(16, 20, 9, 10, 0.78, P.cyanHi);
    c.rect(5, 20, 22, 10, [0, 0, 0, 0]);
    drawPaw(c, 16, 19, P.gold, P.goldHi);
    drawSparkle(c, 24, 9, P.goldHi);
  }],
  ["bouncy_castle", (c) => {
    // Mini turreted bounce castle with joy stars
    c.rect(7, 13, 18, 13, P.blue);
    c.rect(7, 9, 5, 5, P.blueHi);
    c.rect(13.5, 9, 5, 5, P.blueHi);
    c.rect(20, 9, 5, 5, P.blueHi);
    c.ellipse(16, 23, 4, 5, P.purpDk);
    drawStar(c, 16, 6, 3.5, 1.5, P.goldHi, P.white);
  }],
  ["sleepyhead", (c) => {
    // Cozy sleeping mask with floating Zzz
    c.ellipse(11, 17, 5, 4, P.purp);
    c.ellipse(21, 17, 5, 4, P.purp);
    c.rect(11, 14, 10, 5, P.purpHi);
    c.line(9, 17, 13, 17, P.goldHi);
    c.line(19, 17, 23, 17, P.goldHi);
    c.line(13, 7, 17, 7, P.cyanHi);
    c.line(17, 7, 13, 11, P.cyanHi);
    c.line(13, 11, 17, 11, P.cyanHi);
  }],
  ["glider_pilot", (c) => {
    // Goblin canvas hang-glider soaring above clouds
    c.tri(4, 14, 28, 14, 16, 6, P.orange);
    c.tri(8, 14, 24, 14, 16, 8, P.parch);
    c.line(16, 6, 16, 20, P.woodDk);
    c.line(10, 14, 16, 20, P.wood);
    c.line(22, 14, 16, 20, P.wood);
    c.ellipse(11, 24, 5, 2.5, P.white);
    c.ellipse(21, 25, 5, 2.5, P.cyanHi);
  }],
  ["under_the_sea", (c) => {
    // Brass diving helmet with rising aqua bubbles
    c.ellipse(16, 18, 8.5, 8.5, P.bronze);
    c.ellipse(16, 18, 7, 7, P.gold);
    c.ellipse(16, 18, 4.5, 4.5, P.cyan);
    c.ellipse(15, 17, 2, 2, P.cyanHi);
    c.ellipse(9, 7, 2, 2, P.cyanHi);
    c.ellipse(22, 6, 2.5, 2.5, P.white);
  }],
  ["mail_call", (c) => {
    // Wax-sealed parchment envelope
    c.rect(5, 9, 22, 15, P.parch);
    c.rect(7, 11, 18, 11, P.cream);
    c.line(6, 10, 16, 18, P.parchDk);
    c.line(26, 10, 16, 18, P.parchDk);
    c.ellipse(16, 17, 3, 3, P.red);
    c.px(15, 16, P.redHi);
  }],
  ["window_shopper", (c) => {
    // Gold coin pouch + red & blue apothecary vials
    c.ellipse(11, 20, 6.5, 6, P.leather);
    c.rect(9, 12, 4, 3, P.gold);
    c.ellipse(22, 19, 4.5, 5, P.red);
    c.rect(21, 11, 2, 4, P.cream);
    c.ellipse(18, 11, 2.5, 2.5, P.goldHi);
  }],
  ["spirit_regular", (c) => {
    // Glowing cyan Spirit Ankh & gravestone mist
    c.ellipse(16, 10, 4.5, 5, P.cyanHi);
    c.ellipse(16, 10, 2, 2.5, P.blueDk);
    c.rect(14, 14, 4, 12, P.cyan);
    c.rect(10, 16, 12, 3, P.cyanHi);
    c.ellipse(16, 26, 10, 2.5, P.blueHi);
  }],
  ["afraid_of_heights", (c) => {
    // Cliff edge with dizzy drop spiral
    c.rect(4, 14, 10, 14, P.grayDk);
    c.rect(4, 12, 11, 3, P.green);
    c.ring(22, 12, 5, 5, 0.6, P.white);
    c.ring(22, 12, 2.5, 2.5, 0.4, P.cyanHi);
    c.line(22, 19, 22, 26, P.redHi);
    c.px(22, 28, P.redHi);
  }],
  ["over_9000", (c) => {
    // Glowing emerald-gold power scouter visor crackling with aura
    c.rect(5, 11, 16, 10, P.green);
    c.rect(7, 13, 12, 6, P.greenHi);
    c.rect(20, 10, 6, 12, P.steel);
    c.rect(22, 12, 3, 8, P.white);
    // Golden aura crackles
    c.line(8, 7, 11, 10, P.goldHi);
    c.line(18, 6, 16, 10, P.goldHi);
    c.line(10, 22, 7, 26, P.gold);
    c.line(17, 22, 20, 26, P.gold);
  }],

  // 73..78 Social & Hitchhiker
  ["first_playdate", (c) => {
    // Two cozy pawprints side-by-side in a warm heart
    drawHeart(c, 16, 16, 9, P.pink, P.pinkHi);
    c.ellipse(12, 16, 2.4, 2.4, P.white);
    c.ellipse(20, 16, 2.4, 2.4, P.goldHi);
  }],
  ["long_distance_boop", (c) => {
    // Winged heart flying across a dashed arc
    c.px(6, 24, P.cyanHi); c.px(9, 21, P.cyanHi); c.px(12, 19, P.cyanHi);
    c.tri(9, 10, 16, 14, 10, 16, P.white);
    c.tri(27, 10, 20, 14, 26, 16, P.white);
    drawHeart(c, 18, 14, 4.5, P.red, P.redHi);
  }],
  ["snack_courier", (c) => {
    // Ribbon-tied gift box with frosted cupcake
    c.rect(7, 13, 18, 13, P.red);
    c.rect(14, 13, 4, 13, P.goldHi);
    c.rect(7, 18, 18, 3, P.goldHi);
    c.ellipse(13, 10, 3.5, 2.5, P.gold);
    c.ellipse(19, 10, 3.5, 2.5, P.gold);
  }],
  ["campfire_circle", (c) => {
    // Dual roasting marshmallows over a glowing campfire
    drawFlame(c, 16, 25, 13, 14);
    c.line(5, 8, 13, 15, P.wood);
    c.line(27, 8, 19, 15, P.wood);
    c.rect(11, 13, 4, 4, P.white);
    c.rect(17, 13, 4, 4, P.cream);
  }],
  ["odd_couple", (c) => {
    // Contrasting feathered wing & furry paw emblem
    c.ellipse(16, 16, 10, 10, P.bronzeDk);
    c.ellipse(16, 16, 8.5, 8.5, P.blueDk);
    // Feather left
    c.ellipse(11, 16, 3.2, 6, P.cyanHi);
    // Paw right
    c.ellipse(20, 18, 3.2, 3, P.orangeHi);
    c.px(18, 13, P.orangeHi); c.px(20, 12, P.orangeHi); c.px(22, 13, P.orangeHi);
  }],
  ["hitchhiker", (c) => {
    // Iconic folded blue-and-gold Hitchhiker's towel with gold "42" stripe
    c.rect(7, 6, 18, 20, P.blue);
    c.rect(9, 8, 14, 16, P.blueHi);
    c.rect(7, 10, 18, 2, P.goldHi);
    c.rect(7, 21, 18, 2, P.goldHi);
    // Crisp "42" stitch
    c.line(10, 13, 10, 16, P.white);
    c.line(10, 16, 14, 16, P.white);
    c.line(13, 13, 13, 19, P.white);
    c.line(17, 13, 21, 13, P.white);
    c.line(21, 13, 21, 16, P.white);
    c.line(17, 16, 21, 16, P.white);
    c.line(17, 16, 17, 19, P.white);
    c.line(17, 19, 21, 19, P.white);
  }],
];

export function buildMilestoneIcons() {
  const atlas = new Canvas(MILESTONE_ATLAS_COLS * CELL_SIZE, MILESTONE_ATLAS_ROWS * CELL_SIZE);
  for (let i = 0; i < MILESTONE_ICON_ORDER.length; i++) {
    const [, drawFn] = MILESTONE_ICON_ORDER[i];
    const cell = new Canvas(CELL_SIZE, CELL_SIZE);
    drawFn(cell);
    cell.outline(P.ink);
    const col = i % MILESTONE_ATLAS_COLS;
    const row = Math.floor(i / MILESTONE_ATLAS_COLS);
    atlas.blit(cell, col * CELL_SIZE, row * CELL_SIZE);
  }
  return atlas;
}

export function buildContactSheet(atlas) {
  const cols = 10;
  const count = MILESTONE_ICON_ORDER.length;
  const rows = Math.ceil(count / cols);
  const scale = 2; // 64x64 per icon for crisp inspection
  const pad = 8;
  const slot = CELL_SIZE * scale + pad;
  const margin = 16;
  const sheet = new Canvas(margin * 2 + cols * slot - pad, margin * 2 + rows * slot - pad);
  sheet.rect(0, 0, sheet.width, sheet.height, [20, 17, 15, 255]);

  for (let i = 0; i < count; i++) {
    const sc = i % MILESTONE_ATLAS_COLS;
    const sr = Math.floor(i / MILESTONE_ATLAS_COLS);
    const cell = new Canvas(CELL_SIZE, CELL_SIZE);
    for (let y = 0; y < CELL_SIZE; y++) {
      for (let x = 0; x < CELL_SIZE; x++) {
        const p = atlas.get(sc * CELL_SIZE + x, sr * CELL_SIZE + y);
        if (p[3] > 0) cell.px(x, y, p);
      }
    }
    const dc = i % cols;
    const dr = Math.floor(i / cols);
    const dx = margin + dc * slot;
    const dy = margin + dr * slot;
    sheet.rect(dx - 2, dy - 2, CELL_SIZE * scale + 4, CELL_SIZE * scale + 4, [96, 74, 44, 255]);
    sheet.rect(dx, dy, CELL_SIZE * scale, CELL_SIZE * scale, [30, 26, 22, 255]);
    sheet.blitScaled(cell, dx, dy, scale);
  }
  return sheet;
}

// Run directly if invoked from CLI
const isMain = process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));
if (isMain) {
  const atlas = buildMilestoneIcons();
  const outPath = path.join(TEX_DIR, "milestone_icons.tga");
  atlas.writeTGA(outPath);
  console.log(`Generated ${outPath} (${atlas.width}x${atlas.height}, ${MILESTONE_ICON_ORDER.length} unique milestone icons)`);

  if (process.argv.includes("--gallery")) {
    fs.mkdirSync(GALLERY_DIR, { recursive: true });
    const sheet = buildContactSheet(atlas);
    const galleryPath = path.join(GALLERY_DIR, "37-milestone-icons-sheet.png");
    sheet.writePNG(galleryPath);
    console.log(`Generated ${galleryPath} (${sheet.width}x${sheet.height})`);
  }
}
