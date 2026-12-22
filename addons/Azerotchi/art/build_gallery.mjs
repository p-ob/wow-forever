#!/usr/bin/env node
/**
 * Reproducible curated gallery generator for Azerotchi (World of Warcraft: Forever).
 *
 * Reads the live TGA textures under addons/Azerotchi/src/Textures/ and
 * addons/Azerotchi/src/Species/<id>/sprite.tga to render 6 crisp showcase
 * pieces under addons/Azerotchi/art/gallery/:
 *   1. 01-species-roster.png            - All 11 species (Baby + Adult), 12 eggs, 4 live shells
 *   2. 02-adventure-scenes.gif          - Crafting, dining, campfire, and soaring flight
 *   3. 03-combat-outfits.gif            - Role- & gear-matched combat outfits across 4 species
 *   4. 04-professions-and-gathering.gif - Side-profile Engineering, Mining, Herbalism, Alchemy
 *   5. 05-travel-backdrops.png          - All 9 discoverable iconic Azeroth biomes
 *   6. 06-seasonal-and-empty.gif        - Feast of Winter Veil + Empty Shell Tumbleweed
 *
 * Usage:
 *   node addons/Azerotchi/art/build_gallery.mjs
 */

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SRC_DIR = path.resolve(__dirname, "..", "src");
const TEX_DIR = path.join(SRC_DIR, "Textures");
const SP_DIR = path.join(SRC_DIR, "Species");
const GAL_DIR = path.join(__dirname, "gallery");
fs.mkdirSync(GAL_DIR, { recursive: true });

function loadTGA(filePath) {
  const buf = fs.readFileSync(filePath);
  const w = buf.readUInt16LE(12);
  const h = buf.readUInt16LE(14);
  const topDown = (buf[17] & 0x20) !== 0;
  const rgba = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    const sy = topDown ? y : (h - 1 - y);
    for (let x = 0; x < w; x++) {
      const s = 18 + (sy * w + x) * 4;
      const d = (y * w + x) * 4;
      rgba[d] = buf[s + 2];
      rgba[d + 1] = buf[s + 1];
      rgba[d + 2] = buf[s];
      rgba[d + 3] = buf[s + 3];
    }
  }
  return { w, h, rgba };
}

function makeBuf(w, h, r = 18, g = 22, b = 32) {
  const rgba = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    rgba[i * 4] = r;
    rgba[i * 4 + 1] = g;
    rgba[i * 4 + 2] = b;
    rgba[i * 4 + 3] = 255;
  }
  return { w, h, rgba };
}

function fillRect(dst, x0, y0, w, h, r, g, b, a = 255) {
  const al = a / 255;
  for (let y = y0; y < y0 + h; y++) {
    if (y < 0 || y >= dst.h) continue;
    for (let x = x0; x < x0 + w; x++) {
      if (x < 0 || x >= dst.w) continue;
      const di = (y * dst.w + x) * 4;
      dst.rgba[di] = Math.round(r * al + dst.rgba[di] * (1 - al));
      dst.rgba[di + 1] = Math.round(g * al + dst.rgba[di + 1] * (1 - al));
      dst.rgba[di + 2] = Math.round(b * al + dst.rgba[di + 2] * (1 - al));
      dst.rgba[di + 3] = 255;
    }
  }
}

function blit(dst, src, sx, sy, sw, sh, dx, dy, dw, dh, opts = {}) {
  const flipX = opts.flipX === true;
  const flipY = opts.flipY === true;
  const clip = opts.clip || { x0: 0, y0: 0, x1: dst.w, y1: dst.h };
  for (let y = 0; y < dh; y++) {
    const ty = dy + y;
    if (ty < clip.y0 || ty >= clip.y1 || ty < 0 || ty >= dst.h) continue;
    const ry = flipY ? (dh - 1 - y) : y;
    const py = sy + Math.floor((ry * sh) / dh);
    for (let x = 0; x < dw; x++) {
      const tx = dx + x;
      if (tx < clip.x0 || tx >= clip.x1 || tx < 0 || tx >= dst.w) continue;
      const rx = flipX ? (dw - 1 - x) : x;
      const px = sx + Math.floor((rx * sw) / dw);
      const si = (py * src.w + px) * 4;
      const a = src.rgba[si + 3];
      if (a === 0) continue;
      const di = (ty * dst.w + tx) * 4;
      const al = a / 255;
      dst.rgba[di] = Math.round(src.rgba[si] * al + dst.rgba[di] * (1 - al));
      dst.rgba[di + 1] = Math.round(src.rgba[si + 1] * al + dst.rgba[di + 1] * (1 - al));
      dst.rgba[di + 2] = Math.round(src.rgba[si + 2] * al + dst.rgba[di + 2] * (1 - al));
      dst.rgba[di + 3] = 255;
    }
  }
}

function writePNG(filePath, fr) {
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
  ihdr.writeUInt32BE(fr.w, 0);
  ihdr.writeUInt32BE(fr.h, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  const raw = Buffer.alloc((fr.w * 4 + 1) * fr.h);
  for (let y = 0; y < fr.h; y++) {
    const rowStart = y * (fr.w * 4 + 1);
    raw[rowStart] = 0;
    for (let x = 0; x < fr.w * 4; x++) {
      raw[rowStart + 1 + x] = fr.rgba[y * fr.w * 4 + x];
    }
  }
  const out = Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk("IHDR", ihdr),
    chunk("IDAT", zlib.deflateSync(raw)),
    chunk("IEND", Buffer.alloc(0)),
  ]);
  fs.writeFileSync(filePath, out);
  console.log(`  Wrote ${path.relative(process.cwd(), filePath)} (${(out.length / 1024).toFixed(1)} KB)`);
}

function writeGIF(filePath, frames, w, h, delayCs) {
  const palette = new Uint8Array(256 * 3);
  let idx = 0;
  for (let r = 0; r < 6; r++) {
    for (let g = 0; g < 7; g++) {
      for (let b = 0; b < 6; b++) {
        palette[idx * 3] = Math.round((r * 255) / 5);
        palette[idx * 3 + 1] = Math.round((g * 255) / 6);
        palette[idx * 3 + 2] = Math.round((b * 255) / 5);
        idx++;
      }
    }
  }
  const mapColor = (r, g, b) =>
    Math.round((r * 5) / 255) * 42 + Math.round((g * 6) / 255) * 6 + Math.round((b * 5) / 255);
  const out = [];
  const pushStr = (s) => { for (let i = 0; i < s.length; i++) out.push(s.charCodeAt(i)); };
  const pushU16 = (v) => { out.push(v & 255, (v >> 8) & 255); };
  pushStr("GIF89a");
  pushU16(w);
  pushU16(h);
  out.push(0xf7, 0, 0);
  for (let i = 0; i < palette.length; i++) out.push(palette[i]);
  out.push(0x21, 0xff, 11);
  pushStr("NETSCAPE2.0");
  out.push(3, 1, 0, 0, 0);

  function lzwEncode(indices, minCodeSize) {
    const clearCode = 1 << minCodeSize;
    const eoiCode = clearCode + 1;
    let codeSize = minCodeSize + 1;
    let nextCode = eoiCode + 1;
    let dict = new Map();
    const bytes = [];
    let bitBuf = 0;
    let bitCount = 0;
    const emit = (code) => {
      bitBuf |= code << bitCount;
      bitCount += codeSize;
      while (bitCount >= 8) {
        bytes.push(bitBuf & 255);
        bitBuf >>= 8;
        bitCount -= 8;
      }
    };
    emit(clearCode);
    let prefix = indices[0];
    for (let i = 1; i < indices.length; i++) {
      const k = indices[i];
      const key = (prefix << 8) | k;
      const found = dict.get(key);
      if (found !== undefined) {
        prefix = found;
      } else {
        emit(prefix);
        if (nextCode < 4096) {
          dict.set(key, nextCode++);
          if (nextCode > (1 << codeSize) && codeSize < 12) codeSize++;
        } else {
          emit(clearCode);
          dict = new Map();
          codeSize = minCodeSize + 1;
          nextCode = eoiCode + 1;
        }
        prefix = k;
      }
    }
    emit(prefix);
    emit(eoiCode);
    if (bitCount > 0) bytes.push(bitBuf & 255);
    const blocks = [minCodeSize];
    for (let i = 0; i < bytes.length; i += 255) {
      const s = bytes.slice(i, i + 255);
      blocks.push(s.length, ...s);
    }
    blocks.push(0);
    return blocks;
  }

  for (const fr of frames) {
    out.push(0x21, 0xf9, 4, 0, delayCs & 255, (delayCs >> 8) & 255, 0, 0);
    out.push(0x2c);
    pushU16(0); pushU16(0); pushU16(w); pushU16(h);
    out.push(0);
    const indices = new Uint8Array(w * h);
    for (let i = 0; i < w * h; i++) {
      indices[i] = mapColor(fr.rgba[i * 4], fr.rgba[i * 4 + 1], fr.rgba[i * 4 + 2]);
    }
    for (const b of lzwEncode(indices, 8)) out.push(b);
  }
  out.push(0x3b);
  const buf = Buffer.from(out);
  fs.writeFileSync(filePath, buf);
  console.log(`  Wrote ${path.relative(process.cwd(), filePath)} (${(buf.length / 1024).toFixed(1)} KB, ${frames.length} frames)`);
}

// Load shared atlases & all 11 species sheets
const shell = loadTGA(path.join(TEX_DIR, "shell.tga"));
const backdrops = loadTGA(path.join(TEX_DIR, "backdrops.tga"));
const overlays = loadTGA(path.join(TEX_DIR, "overlays.tga"));
const eggs = loadTGA(path.join(TEX_DIR, "eggs.tga"));

const SPECIES_ORDER = [
  "gryphon", "ram", "moonkin", "clockwork", "wolf", "wyvern",
  "raptor", "duskbat", "galestrider", "whelpling", "murloc",
];
const pets = {};
for (const id of SPECIES_ORDER) {
  pets[id] = loadTGA(path.join(SP_DIR, id, "sprite.tga"));
}

function drawShellScene(dst, ox, oy, p, animFrame, elapsed) {
  blit(dst, shell, 0, 0, shell.w, shell.h, ox, oy, 256, 256);
  const screenClip = { x0: ox + 68, y0: oy + 80, x1: ox + 188, y1: oy + 174 };
  blit(dst, backdrops, p.bg[0] * 128 + 4, p.bg[1] * 128 + 16, 120, 94, ox + 68, oy + 80, 120, 94, { clip: screenClip });

  const scx = ox + 128;
  const scy = oy + 127;

  if (p.emptyTumbleweed) {
    // Crimson Adopt pill button + rolling tumbleweed
    fillRect(dst, ox + 82, oy + 102, 92, 20, 138, 32, 36);
    fillRect(dst, ox + 82, oy + 102, 92, 1, 199, 150, 59);
    fillRect(dst, ox + 82, oy + 121, 92, 1, 199, 150, 59);
    fillRect(dst, ox + 82, oy + 102, 1, 20, 199, 150, 59);
    fillRect(dst, ox + 173, oy + 102, 1, 20, 199, 150, 59);
    const t = elapsed % 4.6;
    if (t <= 3.8) {
      const frac = t / 3.8;
      const tx = Math.round(scx - 62 + frac * 124 - 13);
      const bounce = Math.round(Math.abs(Math.sin(t * 5.2)) * 7);
      const ty = scy + 18 - bounce - 13;
      const rot = Math.floor(t * 6) % 4;
      blit(dst, overlays, 0, 13 * 32, 32, 32, tx, ty, 26, 26, {
        flipX: rot === 1 || rot === 2,
        flipY: rot === 2 || rot === 3,
        clip: screenClip,
      });
    }
    return;
  }

  let bob = 0;
  let dx = p.petDx || 0;
  let dy = p.petDy || 0;
  if (p.motion === "soar") {
    dx += Math.round(Math.sin(elapsed * 2.2) * 12);
    dy += Math.round(Math.sin(elapsed * 4.4) * 4) - 4;
  } else if (p.motion === "bob") {
    bob = Math.round(Math.sin(elapsed * Math.PI * 2) * 3);
  } else if (p.motion === "chomp") {
    bob = (animFrame % 2 === 1) ? 1 : 0;
  }

  const petCol = (p.adult ? 4 : 0) + animFrame;
  const petX = scx + dx - 32;
  const petY = scy + dy + bob - 32;
  blit(dst, pets[p.sp], petCol * 32, p.row * 32, 32, 32, petX, petY, 64, 64, { clip: screenClip });

  if (p.ov1 !== undefined) {
    const ovIdx = (animFrame >= 2 && p.ov2 !== undefined) ? p.ov2 : p.ov1;
    const ovCol = ovIdx % 4;
    const ovRow = Math.floor(ovIdx / 4);
    const sz = p.ovSz || 32;
    const ovX = p.ovMode === "worn"
      ? (scx + dx + (p.ovX || 0) - Math.floor(sz / 2))
      : (scx + (p.ovX || 0) - Math.floor(sz / 2));
    const ovY = p.ovMode === "worn"
      ? (scy + dy + bob + (p.ovY || 0) - Math.floor(sz / 2))
      : (scy + (p.ovY || 0) - Math.floor(sz / 2));
    blit(dst, overlays, ovCol * 32, ovRow * 32, 32, 32, ovX, ovY, sz, sz, { clip: screenClip });
  }

  // Optional festive Gingerbread button swap on left shell care socket
  if (p.gingerbreadButton) {
    blit(dst, overlays, 3 * 32, 12 * 32, 32, 32, ox + 76, oy + 194, 24, 24);
  }
}

function renderGridGIF(fileName, panels, cols, rows, nFrames = 16, delayCs = 16) {
  const W = 32 + cols * 264 - 8;
  const H = 32 + rows * 264 - 8;
  const frames = [];
  for (let step = 0; step < nFrames; step++) {
    const f = makeBuf(W, H, 18, 22, 32);
    const animFrame = step % 4;
    const elapsed = step * (delayCs / 100);
    panels.forEach((p, i) => {
      const col = i % cols;
      const row = Math.floor(i / cols);
      drawShellScene(f, 16 + col * 264, 16 + row * 264, p, animFrame, elapsed);
    });
    frames.push(f);
  }
  writeGIF(path.join(GAL_DIR, fileName), frames, W, H, delayCs);
}

console.log("Building curated Azerotchi gallery...");

// 1. 01-species-roster.png (Hero banner: 4 live shells + all 11 species Baby/Adult + all 12 eggs)
{
  const f = makeBuf(1088, 600, 20, 25, 38);
  const heroCards = [
    { sp: "gryphon", bg: [0, 0], row: 1, adult: false, petDy: -4, ovMode: "scene", ov1: 9, ovX: 38, ovY: -26, ovSz: 32 },
    { sp: "ram", bg: [0, 1], row: 1, adult: true, petDy: -4, ovMode: "scene", ov1: 13, ovX: 38, ovY: -26, ovSz: 32 },
    { sp: "duskbat", bg: [2, 2], row: 0, adult: true, petDy: -4, ovMode: "scene", ov1: 6, ovX: 38, ovY: -26, ovSz: 32 },
    { sp: "galestrider", bg: [2, 0], row: 11, adult: false, petDy: -4, ovMode: "worn", ov1: 17, ovX: 6, ovY: -6, ovSz: 28 },
  ];
  heroCards.forEach((p, i) => drawShellScene(f, 20 + i * 264, 18, p, 1, 0.2));
  fillRect(f, 24, 294, 1040, 2, 43, 54, 77);

  SPECIES_ORDER.forEach((id, i) => {
    const rowIdx = i < 6 ? 0 : 1;
    const colIdx = i < 6 ? i : (i - 6);
    const bx = 28 + colIdx * 174;
    const by = 314 + rowIdx * 92;
    blit(f, pets[id], 0, 0, 32, 32, bx, by + 6, 64, 64);
    blit(f, pets[id], 4 * 32, 0, 32, 32, bx + 56, by, 64, 64);
  });

  for (let r = 0; r < 12; r++) {
    blit(f, eggs, 3 * 32, r * 32, 32, 32, 40 + r * 84, 512, 64, 64);
  }
  writePNG(path.join(GAL_DIR, "01-species-roster.png"), f);
}

// 2. 02-adventure-scenes.gif (Crafting, Dining, Campfire, Flight)
renderGridGIF("02-adventure-scenes.gif", [
  { sp: "wyvern", bg: [3, 2], row: 8, adult: true, petDx: -15, petDy: 4, motion: "chomp", ovMode: "scene", ov1: 32, ov2: 38, ovX: 17, ovY: 10, ovSz: 36 },
  { sp: "murloc", bg: [0, 3], row: 8, adult: true, petDx: -16, petDy: 4, motion: "chomp", ovMode: "scene", ov1: 30, ov2: 30, ovX: 18, ovY: 12, ovSz: 34 },
  { sp: "duskbat", bg: [2, 2], row: 10, adult: true, petDx: -14, petDy: 5, ovMode: "scene", ov1: 16, ov2: 16, ovX: 18, ovY: 12, ovSz: 34 },
  { sp: "galestrider", bg: [2, 0], row: 11, adult: true, petDx: 0, petDy: 0, motion: "soar", ovMode: "worn", ov1: 17, ov2: 17, ovX: 6, ovY: -6, ovSz: 28 },
], 2, 2, 16, 16);

// 3. 03-combat-outfits.gif (Role- & gear-matched combat outfits across 4 species)
renderGridGIF("03-combat-outfits.gif", [
  { sp: "gryphon", bg: [1, 1], row: 0, adult: true, petDy: -4, motion: "bob", ovMode: "worn", ov1: 24, ovX: 0, ovY: -18, ovSz: 34 },
  { sp: "moonkin", bg: [0, 0], row: 0, adult: true, petDy: -4, motion: "bob", ovMode: "worn", ov1: 25, ovX: 0, ovY: -22, ovSz: 34 },
  { sp: "whelpling", bg: [3, 2], row: 0, adult: true, petDy: -4, motion: "bob", ovMode: "worn", ov1: 26, ovX: 0, ovY: -19, ovSz: 36 },
  { sp: "wolf", bg: [0, 2], row: 0, adult: true, petDy: -4, motion: "bob", ovMode: "worn", ov1: 28, ovX: 0, ovY: -16, ovSz: 34 },
], 2, 2, 16, 16);

// 4. 04-professions-and-gathering.gif (Engineering, Mining, Herbalism, Alchemy)
renderGridGIF("04-professions-and-gathering.gif", [
  { sp: "clockwork", bg: [1, 0], row: 8, adult: true, petDx: -15, petDy: 4, motion: "chomp", ovMode: "scene", ov1: 36, ov2: 42, ovX: 17, ovY: 10, ovSz: 36 },
  { sp: "ram", bg: [0, 1], row: 8, adult: true, petDx: -15, petDy: 4, motion: "chomp", ovMode: "scene", ov1: 44, ov2: 47, ovX: 17, ovY: 10, ovSz: 36 },
  { sp: "raptor", bg: [1, 2], row: 8, adult: true, petDx: -15, petDy: 4, motion: "chomp", ovMode: "scene", ov1: 45, ov2: 48, ovX: 17, ovY: 10, ovSz: 36 },
  { sp: "wyvern", bg: [2, 2], row: 8, adult: true, petDx: -15, petDy: 4, motion: "chomp", ovMode: "scene", ov1: 34, ov2: 40, ovX: 17, ovY: 10, ovSz: 36 },
], 2, 2, 16, 16);

// 5. 05-travel-backdrops.png (Clean 3x3 showcase of all 9 discoverable Azeroth biomes)
{
  const tileW = 128;
  const tileH = 104;
  const pad = 12;
  const W = pad + 3 * (tileW + pad);
  const H = pad + 3 * (tileH + pad);
  const f = makeBuf(W, H, 18, 22, 32);
  const biomes = [
    { bg: [0, 0], sp: "gryphon", adult: false },     // Elwynn Forest
    { bg: [1, 0], sp: "clockwork", adult: true },    // Tavern Hearth
    { bg: [0, 1], sp: "ram", adult: true },          // Dun Morogh
    { bg: [0, 2], sp: "wolf", adult: true },         // The Barrens
    { bg: [1, 2], sp: "raptor", adult: true },       // Stranglethorn Vale
    { bg: [2, 2], sp: "duskbat", adult: true },      // Duskwood
    { bg: [3, 2], sp: "whelpling", adult: true },    // Blackrock Mountain
    { bg: [0, 3], sp: "murloc", adult: true },       // Westfall Coast
    { bg: [1, 1], sp: "wyvern", adult: true },       // The Deadmines
  ];
  biomes.forEach((b, i) => {
    const col = i % 3;
    const row = Math.floor(i / 3);
    const x = pad + col * (tileW + pad);
    const y = pad + row * (tileH + pad);
    // Bronze border frame
    fillRect(f, x - 2, y - 2, tileW + 4, tileH + 4, 143, 101, 36);
    fillRect(f, x - 1, y - 1, tileW + 2, tileH + 2, 20, 15, 12);
    blit(f, backdrops, b.bg[0] * 128, b.bg[1] * 128 + 12, 128, 104, x, y, tileW, tileH);
    const petCol = b.adult ? 4 : 0;
    blit(f, pets[b.sp], petCol * 32, 0, 32, 32, x + 32, y + 28, 64, 64);
  });
  writePNG(path.join(GAL_DIR, "05-travel-backdrops.png"), f);
}

// 6. 06-seasonal-and-empty.gif (Feast of Winter Veil + Empty Shell Tumbleweed side-by-side)
renderGridGIF("06-seasonal-and-empty.gif", [
  { sp: "ram", bg: [0, 1], row: 1, adult: true, petDy: -4, motion: "bob", ovMode: "worn", ov1: 50, ovX: 0, ovY: -24, ovSz: 32, gingerbreadButton: true },
  { bg: [0, 2], emptyTumbleweed: true },
], 2, 1, 24, 15);

console.log("Gallery build complete.");
