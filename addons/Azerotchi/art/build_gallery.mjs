#!/usr/bin/env node
/**
 * Reproducible CurseForge & README gallery generator for Azerotchi (World of Warcraft: Forever).
 *
 * Reads the live Storybook TGA assets under addons/Azerotchi/src/Textures/ and
 * addons/Azerotchi/src/Species/<id>/sprite_storybook.tga (+ StorybookRig.lua sockets)
 * and optionally composites headless `wowlua screenshot` UI renders (--ui-dir <dir>)
 * to build the curated 1:1 CurseForge gallery under addons/Azerotchi/art/gallery/:
 *
 *   00-curseforge-logo.png          - Project Logo (preserved)
 *   01-hero-shells.png              - All 5 sculpted 3D Shell Finishes with Storybook companions & biomes
 *   02-species-roster.png           - All 17 Storybook species (Baby + Adult) & all 18 eggs
 *   03-living-world-adventures.gif  - Animated 2x2 Storybook shell dioramas (Campfire, Flight, Crafting, Dining)
 *   04-wardrobe-and-cosmetics.png   - Live Pet Info -> Companion UI + 6 Storybook wearables & combat helms
 *   05-shell-and-scenery.png        - Live Pet Info -> Shell & Scenery UI (5 finishes + 9 Storybook biomes)
 *   06-milestones-browser.png       - Live Pet Info -> Milestones two-pane browser (112 bespoke icons)
 *   07-companion-daycare.png        - Live Companion Daycare & Shared Storybook Playpen meadow
 *
 * Usage:
 *   node addons/Azerotchi/art/build_gallery.mjs [--ui-dir <path-to-wowlua-ui-pngs>]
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

// Parse CLI args (--ui-dir <dir>)
let uiDir = null;
for (let i = 2; i < process.argv.length; i++) {
  if (process.argv[i] === "--ui-dir" && process.argv[i + 1]) {
    uiDir = path.resolve(process.argv[++i]);
  }
}

// ============================================================================
// Image I/O (TGA Type-2 + RLE Type-10, PNG read/write, Median-Cut GIF89a)
// ============================================================================

function loadTGA(filePath) {
  const buf = fs.readFileSync(filePath);
  const idLen = buf[0];
  const imageType = buf[2];
  const w = buf.readUInt16LE(12);
  const h = buf.readUInt16LE(14);
  const bpp = buf[16];
  const desc = buf[17];
  const topDown = (desc & 0x20) !== 0;
  const bytesPerPx = bpp >> 3;
  if (bytesPerPx !== 3 && bytesPerPx !== 4) {
    throw new Error(`Unsupported TGA bpp=${bpp} in ${filePath}`);
  }
  const rgba = new Uint8Array(w * h * 4);
  let pos = 18 + idLen;

  const setPixel = (pxIndex, b, g, r, a) => {
    const x = pxIndex % w;
    const rawY = Math.floor(pxIndex / w);
    const y = topDown ? rawY : (h - 1 - rawY);
    const d = (y * w + x) * 4;
    rgba[d] = r;
    rgba[d + 1] = g;
    rgba[d + 2] = b;
    rgba[d + 3] = a;
  };

  if (imageType === 2) {
    const total = w * h;
    for (let i = 0; i < total; i++) {
      const b = buf[pos++];
      const g = buf[pos++];
      const r = buf[pos++];
      const a = bytesPerPx === 4 ? buf[pos++] : 255;
      setPixel(i, b, g, r, a);
    }
  } else if (imageType === 10) {
    const total = w * h;
    let i = 0;
    while (i < total) {
      const hdr = buf[pos++];
      const count = (hdr & 0x7f) + 1;
      if ((hdr & 0x80) !== 0) {
        const b = buf[pos++];
        const g = buf[pos++];
        const r = buf[pos++];
        const a = bytesPerPx === 4 ? buf[pos++] : 255;
        for (let k = 0; k < count && i < total; k++, i++) {
          setPixel(i, b, g, r, a);
        }
      } else {
        for (let k = 0; k < count && i < total; k++, i++) {
          const b = buf[pos++];
          const g = buf[pos++];
          const r = buf[pos++];
          const a = bytesPerPx === 4 ? buf[pos++] : 255;
          setPixel(i, b, g, r, a);
        }
      }
    }
  } else {
    throw new Error(`Unsupported TGA imageType=${imageType} in ${filePath}`);
  }
  return { w, h, rgba };
}

function loadPNG(filePath) {
  const buf = fs.readFileSync(filePath);
  if (buf.readUInt32BE(0) !== 0x89504e47) {
    throw new Error(`Not a valid PNG: ${filePath}`);
  }
  let pos = 8;
  let w = 0, h = 0, bitDepth = 8, colorType = 6;
  const idats = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos);
    const type = buf.toString("ascii", pos + 4, pos + 8);
    const data = buf.subarray(pos + 8, pos + 8 + len);
    pos += 12 + len;
    if (type === "IHDR") {
      w = data.readUInt32BE(0);
      h = data.readUInt32BE(4);
      bitDepth = data[8];
      colorType = data[9];
    } else if (type === "IDAT") {
      idats.push(data);
    } else if (type === "IEND") {
      break;
    }
  }
  if (bitDepth !== 8 || (colorType !== 6 && colorType !== 2)) {
    throw new Error(`Unsupported PNG format (bitDepth=${bitDepth}, colorType=${colorType}) in ${filePath}`);
  }
  const bpp = colorType === 6 ? 4 : 3;
  const stride = w * bpp;
  const raw = zlib.inflateSync(Buffer.concat(idats));
  const recon = new Uint8Array(h * stride);
  const paeth = (a, b, c) => {
    const p = a + b - c;
    const pa = Math.abs(p - a);
    const pb = Math.abs(p - b);
    const pc = Math.abs(p - c);
    return (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
  };
  for (let y = 0; y < h; y++) {
    const filter = raw[y * (stride + 1)];
    const srcOff = y * (stride + 1) + 1;
    const dstOff = y * stride;
    for (let x = 0; x < stride; x++) {
      const val = raw[srcOff + x];
      const a = x >= bpp ? recon[dstOff + x - bpp] : 0;
      const b = y > 0 ? recon[dstOff - stride + x] : 0;
      const c = (x >= bpp && y > 0) ? recon[dstOff - stride + x - bpp] : 0;
      let out = val;
      if (filter === 1) out = (val + a) & 255;
      else if (filter === 2) out = (val + b) & 255;
      else if (filter === 3) out = (val + ((a + b) >> 1)) & 255;
      else if (filter === 4) out = (val + paeth(a, b, c)) & 255;
      recon[dstOff + x] = out;
    }
  }
  const rgba = new Uint8Array(w * h * 4);
  if (bpp === 4) {
    rgba.set(recon);
  } else {
    for (let i = 0; i < w * h; i++) {
      rgba[i * 4] = recon[i * 3];
      rgba[i * 4 + 1] = recon[i * 3 + 1];
      rgba[i * 4 + 2] = recon[i * 3 + 2];
      rgba[i * 4 + 3] = 255;
    }
  }
  return { w, h, rgba };
}

function makeBuf(w, h, r = 18, g = 21, b = 30) {
  const rgba = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    rgba[i * 4] = r;
    rgba[i * 4 + 1] = g;
    rgba[i * 4 + 2] = b;
    rgba[i * 4 + 3] = 255;
  }
  return { w, h, rgba };
}

function fillGradV(dst, x0, y0, w, h, cTop, cBot) {
  for (let y = 0; y < h; y++) {
    const ty = y0 + y;
    if (ty < 0 || ty >= dst.h) continue;
    const t = h > 1 ? y / (h - 1) : 0;
    const r = Math.round(cTop[0] + (cBot[0] - cTop[0]) * t);
    const g = Math.round(cTop[1] + (cBot[1] - cTop[1]) * t);
    const b = Math.round(cTop[2] + (cBot[2] - cTop[2]) * t);
    for (let x = 0; x < w; x++) {
      const tx = x0 + x;
      if (tx < 0 || tx >= dst.w) continue;
      const di = (ty * dst.w + tx) * 4;
      dst.rgba[di] = r;
      dst.rgba[di + 1] = g;
      dst.rgba[di + 2] = b;
      dst.rgba[di + 3] = 255;
    }
  }
}

function fillRect(dst, x0, y0, w, h, r, g, b, a = 255) {
  const al = a / 255;
  const xi0 = Math.max(0, Math.round(x0));
  const yi0 = Math.max(0, Math.round(y0));
  const xi1 = Math.min(dst.w, Math.round(x0 + w));
  const yi1 = Math.min(dst.h, Math.round(y0 + h));
  for (let y = yi0; y < yi1; y++) {
    for (let x = xi0; x < xi1; x++) {
      const di = (y * dst.w + x) * 4;
      dst.rgba[di] = Math.round(r * al + dst.rgba[di] * (1 - al));
      dst.rgba[di + 1] = Math.round(g * al + dst.rgba[di + 1] * (1 - al));
      dst.rgba[di + 2] = Math.round(b * al + dst.rgba[di + 2] * (1 - al));
      dst.rgba[di + 3] = 255;
    }
  }
}

function drawBronzeBorder(dst, x, y, w, h, outer = [194, 148, 66], inner = [78, 56, 28]) {
  fillRect(dst, x, y, w, 2, outer[0], outer[1], outer[2], 255);
  fillRect(dst, x, y + h - 2, w, 2, outer[0], outer[1], outer[2], 255);
  fillRect(dst, x, y, 2, h, outer[0], outer[1], outer[2], 255);
  fillRect(dst, x + w - 2, y, 2, h, outer[0], outer[1], outer[2], 255);
  fillRect(dst, x + 2, y + 2, w - 4, 1, inner[0], inner[1], inner[2], 200);
  fillRect(dst, x + 2, y + h - 3, w - 4, 1, inner[0], inner[1], inner[2], 200);
  fillRect(dst, x + 2, y + 2, 1, h - 4, inner[0], inner[1], inner[2], 200);
  fillRect(dst, x + w - 3, y + 2, 1, h - 4, inner[0], inner[1], inner[2], 200);
}

/** Bilinear-sampled alpha-blended blit (with optional tint, alpha, additive, flipX, clip). */
function blit(dst, src, sx, sy, sw, sh, dx, dy, dw, dh, opts = {}) {
  const flipX = opts.flipX === true;
  const clip = opts.clip || { x0: 0, y0: 0, x1: dst.w, y1: dst.h };
  const tint = opts.tint || null;
  const alphaMul = opts.alpha !== undefined ? opts.alpha : 1.0;
  const additive = opts.additive === true;

  const dxi = Math.round(dx);
  const dyi = Math.round(dy);
  const dwi = Math.max(1, Math.round(dw));
  const dhi = Math.max(1, Math.round(dh));

  const maxSx = sx + sw - 1;
  const maxSy = sy + sh - 1;

  for (let y = 0; y < dhi; y++) {
    const ty = dyi + y;
    if (ty < clip.y0 || ty >= clip.y1 || ty < 0 || ty >= dst.h) continue;
    const v = ((y + 0.5) * sh) / dhi - 0.5;
    const sy0 = Math.max(sx >= 0 ? sy : 0, Math.min(maxSy, sy + Math.floor(v)));
    const sy1 = Math.min(maxSy, sy0 + 1);
    const fy = Math.max(0, Math.min(1, v - Math.floor(v)));

    for (let x = 0; x < dwi; x++) {
      const tx = dxi + x;
      if (tx < clip.x0 || tx >= clip.x1 || tx < 0 || tx >= dst.w) continue;
      const rx = flipX ? (dwi - 1 - x) : x;
      const u = ((rx + 0.5) * sw) / dwi - 0.5;
      const sx0 = Math.max(sx, Math.min(maxSx, sx + Math.floor(u)));
      const sx1 = Math.min(maxSx, sx0 + 1);
      const fx = Math.max(0, Math.min(1, u - Math.floor(u)));

      const i00 = (sy0 * src.w + sx0) * 4;
      const i10 = (sy0 * src.w + sx1) * 4;
      const i01 = (sy1 * src.w + sx0) * 4;
      const i11 = (sy1 * src.w + sx1) * 4;

      const w00 = (1 - fx) * (1 - fy);
      const w10 = fx * (1 - fy);
      const w01 = (1 - fx) * fy;
      const w11 = fx * fy;

      const a00 = src.rgba[i00 + 3], a10 = src.rgba[i10 + 3], a01 = src.rgba[i01 + 3], a11 = src.rgba[i11 + 3];
      const a = a00 * w00 + a10 * w10 + a01 * w01 + a11 * w11;
      if (a <= 1) continue;

      // Premultiplied interpolation avoids dark fringes around alpha edges
      const rSum = src.rgba[i00] * a00 * w00 + src.rgba[i10] * a10 * w10 + src.rgba[i01] * a01 * w01 + src.rgba[i11] * a11 * w11;
      const gSum = src.rgba[i00 + 1] * a00 * w00 + src.rgba[i10 + 1] * a10 * w10 + src.rgba[i01 + 1] * a01 * w01 + src.rgba[i11 + 1] * a11 * w11;
      const bSum = src.rgba[i00 + 2] * a00 * w00 + src.rgba[i10 + 2] * a10 * w10 + src.rgba[i01 + 2] * a01 * w01 + src.rgba[i11 + 2] * a11 * w11;

      let r = rSum / a;
      let g = gSum / a;
      let b = bSum / a;
      if (tint) {
        r *= tint[0];
        g *= tint[1];
        b *= tint[2];
      }
      const al = Math.min(1, (a / 255) * alphaMul);
      const di = (ty * dst.w + tx) * 4;
      if (additive) {
        dst.rgba[di] = Math.min(255, Math.round(dst.rgba[di] + r * al));
        dst.rgba[di + 1] = Math.min(255, Math.round(dst.rgba[di + 1] + g * al));
        dst.rgba[di + 2] = Math.min(255, Math.round(dst.rgba[di + 2] + b * al));
      } else {
        dst.rgba[di] = Math.round(r * al + dst.rgba[di] * (1 - al));
        dst.rgba[di + 1] = Math.round(g * al + dst.rgba[di + 1] * (1 - al));
        dst.rgba[di + 2] = Math.round(b * al + dst.rgba[di + 2] * (1 - al));
      }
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
    chunk("IDAT", zlib.deflateSync(raw, { level: 9 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
  fs.writeFileSync(filePath, out);
  console.log(`  Wrote ${path.relative(process.cwd(), filePath)} (${fr.w}x${fr.h}, ${(out.length / 1024).toFixed(1)} KB)`);
}

/** Adaptive median-cut 256-color GIF89a encoder for rich Storybook gouache palettes. */
function buildMedianCutPalette(frames) {
  const counts = new Map();
  for (let fi = 0; fi < frames.length; fi += Math.max(1, Math.floor(frames.length / 6))) {
    const rgba = frames[fi].rgba;
    for (let i = 0; i < rgba.length; i += 8) {
      const r = rgba[i] & 0xf8;
      const g = rgba[i + 1] & 0xf8;
      const b = rgba[i + 2] & 0xf8;
      const key = (r << 16) | (g << 8) | b;
      counts.set(key, (counts.get(key) || 0) + 1);
    }
  }
  const entries = [];
  for (const [key, count] of counts.entries()) {
    entries.push({ r: (key >> 16) & 255, g: (key >> 8) & 255, b: key & 255, count });
  }
  const boxes = [entries];
  while (boxes.length < 256) {
    let bestIdx = -1;
    let bestScore = -1;
    let bestAxis = "r";
    for (let i = 0; i < boxes.length; i++) {
      const box = boxes[i];
      if (box.length < 2) continue;
      let rMin = 255, rMax = 0, gMin = 255, gMax = 0, bMin = 255, bMax = 0;
      for (const e of box) {
        if (e.r < rMin) rMin = e.r; if (e.r > rMax) rMax = e.r;
        if (e.g < gMin) gMin = e.g; if (e.g > gMax) gMax = e.g;
        if (e.b < bMin) bMin = e.b; if (e.b > bMax) bMax = e.b;
      }
      const dr = rMax - rMin, dg = gMax - gMin, db = bMax - bMin;
      const span = Math.max(dr, dg, db);
      if (span === 0) continue;
      if (span > bestScore) {
        bestScore = span;
        bestIdx = i;
        bestAxis = (dg >= dr && dg >= db) ? "g" : (dr >= db ? "r" : "b");
      }
    }
    if (bestIdx < 0) break;
    const box = boxes.splice(bestIdx, 1)[0];
    box.sort((a, b) => a[bestAxis] - b[bestAxis]);
    let total = 0;
    for (const e of box) total += e.count;
    let acc = 0, split = 1;
    for (let i = 0; i < box.length - 1; i++) {
      acc += box[i].count;
      if (acc >= total / 2) { split = i + 1; break; }
    }
    boxes.push(box.slice(0, split), box.slice(split));
  }
  const palette = new Uint8Array(256 * 3);
  const colors = [];
  for (let i = 0; i < boxes.length; i++) {
    let rs = 0, gs = 0, bs = 0, w = 0;
    for (const e of boxes[i]) {
      rs += e.r * e.count; gs += e.g * e.count; bs += e.b * e.count; w += e.count;
    }
    const r = Math.min(255, Math.round(rs / w + 3));
    const g = Math.min(255, Math.round(gs / w + 3));
    const b = Math.min(255, Math.round(bs / w + 3));
    palette[i * 3] = r; palette[i * 3 + 1] = g; palette[i * 3 + 2] = b;
    colors.push([r, g, b]);
  }
  const lut = new Uint8Array(32 * 32 * 32);
  for (let r5 = 0; r5 < 32; r5++) {
    const r = (r5 << 3) + 4;
    for (let g5 = 0; g5 < 32; g5++) {
      const g = (g5 << 3) + 4;
      for (let b5 = 0; b5 < 32; b5++) {
        const b = (b5 << 3) + 4;
        let best = 0, bestD = 1e9;
        for (let i = 0; i < colors.length; i++) {
          const dr = r - colors[i][0], dg = g - colors[i][1], db = b - colors[i][2];
          const d = dr * dr * 2 + dg * dg * 4 + db * db;
          if (d < bestD) { bestD = d; best = i; }
        }
        lut[(r5 << 10) | (g5 << 5) | b5] = best;
      }
    }
  }
  return { palette, lut };
}

function writeGIF(filePath, frames, w, h, delayCs) {
  const { palette, lut } = buildMedianCutPalette(frames);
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
    let bitBuf = 0, bitCount = 0;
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
      const r5 = fr.rgba[i * 4] >> 3;
      const g5 = fr.rgba[i * 4 + 1] >> 3;
      const b5 = fr.rgba[i * 4 + 2] >> 3;
      indices[i] = lut[(r5 << 10) | (g5 << 5) | b5];
    }
    for (const b of lzwEncode(indices, 8)) out.push(b);
  }
  out.push(0x3b);
  const buf = Buffer.from(out);
  fs.writeFileSync(filePath, buf);
  console.log(`  Wrote ${path.relative(process.cwd(), filePath)} (${w}x${h}, ${(buf.length / 1024).toFixed(1)} KB, ${frames.length} frames)`);
}

// ============================================================================
// Storybook Rig Socket Parser (mirrors Core/Paperdoll.lua canonical placement)
// ============================================================================

const CANONICAL_RIM = { crown: 0.78, eyes: 0.50, neck: 0.50, hull: 0.35 };

function parseStorybookRig(speciesId) {
  const rigPath = path.join(SP_DIR, speciesId, "StorybookRig.lua");
  const text = fs.readFileSync(rigPath, "utf8");
  const rig = { baby: {}, adult: {} };
  for (const stage of ["baby", "adult"]) {
    const stMatch = text.match(new RegExp(`\\b${stage}\\s*=\\s*\\{([\\s\\S]*?)\\n        \\},`));
    if (!stMatch) continue;
    const block = stMatch[1];
    const poseRegex = /(\w+)\s*=\s*\{([\s\S]*?)\n            \},/g;
    let pm;
    while ((pm = poseRegex.exec(block)) !== null) {
      const pose = pm[1];
      const pBody = pm[2];
      const frames = [];
      const lineRegex = /\{\s*crown\s*=\s*\{\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\}\s*,\s*eyes\s*=\s*\{\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\}\s*,\s*neck\s*=\s*\{\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\}\s*,\s*hull\s*=\s*\{\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\}\s*\}/g;
      let lm;
      while ((lm = lineRegex.exec(pBody)) !== null) {
        frames.push({
          crown: [parseFloat(lm[1]), parseFloat(lm[2])],
          eyes:  [parseFloat(lm[3]), parseFloat(lm[4])],
          neck:  [parseFloat(lm[5]), parseFloat(lm[6])],
          hull:  [parseFloat(lm[7]), parseFloat(lm[8])],
        });
      }
      if (frames.length > 0) rig[stage][pose] = frames;
    }
  }
  return rig;
}

// ============================================================================
// Load Live Storybook Atlases & All 17 Species
// ============================================================================

const SHELL_FINISHES = [
  { id: "bronze",    file: "shell.tga",           btnTint: [1.00, 0.85, 0.42], runeGlow: [1.00, 0.72, 0.25] },
  { id: "stormwind", file: "shell_stormwind.tga", btnTint: [0.92, 0.96, 1.00], runeGlow: [0.45, 0.78, 1.00] },
  { id: "orgrimmar", file: "shell_orgrimmar.tga", btnTint: [1.00, 0.82, 0.46], runeGlow: [1.00, 0.42, 0.22] },
  { id: "dalaran",   file: "shell_dalaran.tga",   btnTint: [1.00, 0.89, 0.54], runeGlow: [0.82, 0.48, 1.00] },
  { id: "emerald",   file: "shell_emerald.tga",   btnTint: [1.00, 0.90, 0.48], runeGlow: [0.36, 1.00, 0.56] },
];

const shells = {};
for (const sf of SHELL_FINISHES) {
  shells[sf.id] = loadTGA(path.join(TEX_DIR, sf.file));
}
const shellButtons = loadTGA(path.join(TEX_DIR, "shell_buttons.tga"));
const shellRunes = loadTGA(path.join(TEX_DIR, "shell_runes.tga"));
const backdrops = loadTGA(path.join(TEX_DIR, "backdrops_storybook.tga"));
const overlays = loadTGA(path.join(TEX_DIR, "overlays_storybook.tga"));
const cosmetics = loadTGA(path.join(TEX_DIR, "cosmetics_storybook.tga"));
const eggs = loadTGA(path.join(TEX_DIR, "eggs_storybook.tga"));

const STARTER_SPECIES = [
  "gryphon", "ram", "moonkin", "clockwork", "wolf",
  "wyvern", "raptor", "duskbat", "galestrider",
];
const UNLOCKABLE_SPECIES = [
  "whelpling", "murloc", "pug", "skyborne_bear", "gnoll", "corehound", "onyxian", "firelord",
];
const ALL_SPECIES = [...STARTER_SPECIES, ...UNLOCKABLE_SPECIES];

const pets = {};
const rigs = {};
for (const id of ALL_SPECIES) {
  pets[id] = loadTGA(path.join(SP_DIR, id, "sprite_storybook.tga"));
  rigs[id] = parseStorybookRig(id);
}

// Cosmetics catalog matching Assets.STORYBOOK_COSMETICS (4x21 of 64x64, 2px gutters)
const COSMETIC_DEF = {
  dungeon_crown:    { row: 0,  socket: "crown", size: 32, sideSize: 27 },
  tavern_scarf:     { row: 1,  socket: "neck",  size: 31, sideSize: 29 },
  explorer_goggles: { row: 5,  socket: "eyes",  size: 25, sideSize: 15 },
  adventurer_cap:   { row: 6,  socket: "crown", size: 43, sideSize: 35 },
  elder_starlight:  { row: 10, socket: "crown", size: 32, sideSize: 26 },
  brewfest_hat:     { row: 13, socket: "crown", size: 38, sideSize: 31 },
  gear_twohand:     { row: 19, socket: "crown", size: 37, sideSize: 33 },
  firelord_helm:    { row: 20, socket: "crown", size: 42, sideSize: 35 },
};

// Backdrop cell coordinates in backdrops_storybook.tga (4x4 of 256x256, 2px gutters)
const BACKDROP_CELL = {
  forest: [0, 0], inn: [1, 0], sky: [2, 0], ocean: [3, 0],
  snow: [0, 1], dungeon: [1, 1], underwater: [2, 1], camp: [3, 1],
  desert: [0, 2], jungle: [1, 2], spooky: [2, 2], volcanic: [3, 2],
  coastal: [0, 3], graveyard: [1, 3],
};

function blitPetWithWearable(dst, speciesId, stage, pose, row, frameIdx, cx, cy, petSize, wearable, clip) {
  const col = (stage === "adult" ? 4 : 0) + (frameIdx % 4);
  const petX = cx - petSize / 2;
  const petY = cy - petSize / 2;
  blit(dst, pets[speciesId], col * 128 + 2, row * 128 + 2, 124, 124, petX, petY, petSize, petSize, { clip });

  if (!wearable) return;
  const rigStage = rigs[speciesId]?.[stage];
  const poseFrames = rigStage?.[pose] || rigStage?.idle;
  const frameSockets = poseFrames?.[frameIdx % (poseFrames?.length || 1)];
  const pt = frameSockets?.[wearable.socket] || [0, 0.25];
  const scale = petSize / 64;
  const isSide = pose.includes("side");
  const wSize = (isSide ? (wearable.sideSize || wearable.size) : wearable.size) * scale * (stage === "baby" ? 0.9237 : 1.0);
  const rim = CANONICAL_RIM[wearable.socket] ?? 0.78;
  const sockX = cx + pt[0] * petSize;
  const sockY = cy - pt[1] * petSize; // Y-up in StorybookRig.lua -> Y-down in image pixels
  const wx = sockX - wSize / 2;
  const wy = sockY - rim * wSize;

  if (wearable.atlas === "overlay") {
    const ovCol = wearable.cell % 4;
    const ovRow = Math.floor(wearable.cell / 4);
    blit(dst, overlays, ovCol * 64 + 2, ovRow * 64 + 2, 60, 60, wx, wy, wSize, wSize, { clip });
  } else {
    const cCol = isSide ? 1 : 0;
    blit(dst, cosmetics, cCol * 64 + 2, wearable.row * 64 + 2, 60, 60, wx, wy, wSize, wSize, { clip });
  }
}

/** Renders a full 3D sculpted Heirloom Shell at (ox, oy) sized `shellSz x shellSz`. */
function drawStorybookShell(dst, ox, oy, shellSz, opts, frameIdx = 0, elapsed = 0) {
  const s = shellSz / 256;
  const sf = SHELL_FINISHES.find((f) => f.id === (opts.finish || "bronze")) || SHELL_FINISHES[0];

  // 1. Sculpted 3D Shell body first (LCD screen sits cleanly on top of the dark glass recess)
  blit(dst, shells[sf.id], 0, 0, 512, 512, ox, oy, shellSz, shellSz);

  // 2. Recessed LCD backdrop (matches ShellUI viewport bounds)
  const scrX = Math.round(ox + 68 * s);
  const scrY = Math.round(oy + 80 * s);
  const scrW = Math.round(120 * s);
  const scrH = Math.round(94 * s);
  const screenClip = { x0: scrX, y0: scrY, x1: scrX + scrW, y1: scrY + scrH };

  const bgCell = BACKDROP_CELL[opts.backdrop || "forest"] || [0, 0];
  blit(dst, backdrops, bgCell[0] * 256 + 2, bgCell[1] * 256 + 2, 252, 252, scrX, scrY, scrW, scrH, { clip: screenClip });

  // 3. Companion + optional scene overlay inside LCD
  const scx = ox + 128 * s;
  const scy = oy + 132 * s;
  let bob = 0, dx = (opts.petDx || 0) * s, dy = (opts.petDy || 0) * s;
  if (opts.motion === "soar") {
    dx += Math.sin(elapsed * 2.4) * 10 * s;
    dy += Math.sin(elapsed * 4.8) * 3.5 * s - 4 * s;
  } else if (opts.motion === "chomp") {
    bob = (frameIdx % 2 === 1) ? 1.5 * s : 0;
  } else if (opts.motion === "bob") {
    bob = Math.sin(elapsed * Math.PI * 2) * 2.5 * s;
  }

  const petSize = 68 * s;
  const wearable = opts.cosmetic
    ? COSMETIC_DEF[opts.cosmetic]
    : (opts.wornOverlay ? opts.wornOverlay : null);

  blitPetWithWearable(
    dst,
    opts.species,
    opts.stage || "adult",
    opts.pose || "idle",
    opts.row ?? 0,
    frameIdx,
    scx + dx,
    scy + dy + bob,
    petSize,
    wearable,
    screenClip
  );

  if (opts.sceneOverlay) {
    const ovId = (frameIdx >= 2 && opts.sceneOverlay.cell2 !== undefined)
      ? opts.sceneOverlay.cell2
      : opts.sceneOverlay.cell1;
    const ovCol = ovId % 4;
    const ovRow = Math.floor(ovId / 4);
    const ovSz = (opts.sceneOverlay.size || 38) * s;
    const ovX = scx + (opts.sceneOverlay.dx || 18) * s - ovSz / 2;
    const ovY = scy + (opts.sceneOverlay.dy || 10) * s - ovSz / 2;
    blit(dst, overlays, ovCol * 64 + 2, ovRow * 64 + 2, 60, 60, ovX, ovY, ovSz, ovSz, { clip: screenClip });
  }

  // Subtle recessed inner LCD bezel shadow
  fillRect(dst, scrX, scrY, scrW, Math.max(2, Math.round(3 * s)), 10, 8, 6, 95);
  fillRect(dst, scrX, scrY, Math.max(2, Math.round(2 * s)), scrH, 10, 8, 6, 70);
  fillRect(dst, scrX + scrW - Math.max(2, Math.round(2 * s)), scrY, Math.max(2, Math.round(2 * s)), scrH, 10, 8, 6, 70);
  fillRect(dst, scrX, scrY + scrH - Math.max(2, Math.round(2 * s)), scrW, Math.max(2, Math.round(2 * s)), 10, 8, 6, 85);

  // 4. Optional glowing carved flank runes (additive)
  const runeAlpha = opts.runePulse
    ? (0.45 + 0.50 * (0.5 + 0.5 * Math.sin(elapsed * 3.6)))
    : (opts.runeAlpha ?? 0.35);
  if (runeAlpha > 0.01) {
    blit(dst, shellRunes, 0, 0, shellRunes.w, shellRunes.h, ox, oy, shellSz, shellSz, {
      tint: sf.runeGlow,
      alpha: runeAlpha,
      additive: true,
    });
  }

  // 5. Inlaid Emerald Status Jewel
  const jw = Math.round(18 * s), jh = Math.round(6 * s);
  const jx = Math.round(ox + 128 * s - jw / 2);
  const jy = Math.round(oy + 61 * s - jh / 2);
  fillRect(dst, jx - 1, jy - 1, jw + 2, jh + 2, 26, 20, 14, 230);
  fillRect(dst, jx, jy, jw, jh, 58, 214, 114, 245);
  fillRect(dst, jx + 2, jy + 1, jw - 4, Math.max(1, Math.round(2 * s)), 156, 245, 184, 175);

  // 6. Embossed metallic care button icons (Snack, Pet, Nap)
  const btnCoords = [
    [90, 200, 0],
    [128, 204, 1],
    [166, 200, 2],
  ];
  const bSz = 22 * s;
  for (const [bx, by, col] of btnCoords) {
    blit(dst, shellButtons, col * 64, 0, 64, 64, ox + bx * s - bSz / 2, oy + by * s - bSz / 2, bSz, bSz, {
      tint: sf.btnTint,
    });
  }
}

function matUIScreenshot(srcPngPath, outPngPath, pad = 20) {
  const img = loadPNG(srcPngPath);
  const W = img.w + pad * 2;
  const H = img.h + pad * 2;
  const canvas = makeBuf(W, H, 14, 16, 22);
  fillGradV(canvas, 0, 0, W, H, [20, 23, 33], [12, 14, 21]);
  blit(canvas, img, 0, 0, img.w, img.h, pad, pad, img.w, img.h);
  drawBronzeBorder(canvas, 4, 4, W - 8, H - 8, [160, 122, 54], [60, 44, 22]);
  writePNG(outPngPath, canvas);
}

// ============================================================================
// Generate Curated CurseForge Gallery
// ============================================================================

console.log("Building curated Storybook CurseForge gallery for Azerotchi...");

// 1. 01-hero-shells.png — All 5 sculpted 3D Shell Finishes with Storybook companions & biomes
{
  const shellSz = 280;
  const gap = 12;
  const padX = 24;
  const padY = 26;
  const W = padX * 2 + 5 * shellSz + 4 * gap;
  const H = padY * 2 + shellSz;
  const f = makeBuf(W, H);
  fillGradV(f, 0, 0, W, H, [24, 28, 42], [14, 17, 26]);
  drawBronzeBorder(f, 6, 6, W - 12, H - 12);

  const showcase = [
    { finish: "bronze",    species: "gryphon",   stage: "baby",  backdrop: "forest",   pose: "idle", row: 0 },
    { finish: "stormwind", species: "gryphon",   stage: "adult", backdrop: "snow",     pose: "idle", row: 0, cosmetic: "dungeon_crown" },
    { finish: "orgrimmar", species: "wolf",      stage: "adult", backdrop: "desert",   pose: "idle", row: 0, cosmetic: "gear_twohand" },
    { finish: "dalaran",   species: "moonkin",   stage: "adult", backdrop: "spooky",   pose: "idle", row: 0, cosmetic: "elder_starlight" },
    { finish: "emerald",   species: "whelpling", stage: "adult", backdrop: "jungle",   pose: "idle", row: 0, cosmetic: "explorer_goggles" },
  ];

  showcase.forEach((sc, i) => {
    const x = padX + i * (shellSz + gap);
    drawStorybookShell(f, x, padY, shellSz, sc, 0, 0);
  });

  writePNG(path.join(GAL_DIR, "01-hero-shells.png"), f);
}

// 2. 02-species-roster.png — All 17 Storybook Species (Baby + Adult) & All 18 Eggs
{
  const W = 1440;
  const H = 820;
  const f = makeBuf(W, H);
  fillGradV(f, 0, 0, W, H, [24, 28, 42], [14, 17, 26]);
  drawBronzeBorder(f, 8, 8, W - 16, H - 16);

  const drawSpeciesPair = (id, cx, cy, cardW, cardH, borderCol) => {
    const x0 = Math.round(cx - cardW / 2);
    const y0 = Math.round(cy - cardH / 2);
    fillRect(f, x0, y0, cardW, cardH, 28, 33, 48, 225);
    drawBronzeBorder(f, x0, y0, cardW, cardH, borderCol, [40, 32, 22]);
    // Baby on left, Adult on right
    const babySz = 96;
    const adultSz = 112;
    blit(f, pets[id], 0 * 128 + 2, 0 * 128 + 2, 124, 124, cx - 100, cy - babySz / 2 + 6, babySz, babySz);
    blit(f, pets[id], 4 * 128 + 2, 0 * 128 + 2, 124, 124, cx - 8, cy - adultSz / 2, adultSz, adultSz);
  };

  // Top 2 rows: 9 Starter Companions (5 on row 1, 4 centered on row 2)
  const cardW = 248, cardH = 128, gapX = 20, gapY = 18;
  for (let i = 0; i < 5; i++) {
    const totalW = 5 * cardW + 4 * gapX;
    const startX = (W - totalW) / 2 + cardW / 2;
    drawSpeciesPair(STARTER_SPECIES[i], startX + i * (cardW + gapX), 104, cardW, cardH, [168, 134, 72]);
  }
  for (let i = 0; i < 4; i++) {
    const totalW = 4 * cardW + 3 * gapX;
    const startX = (W - totalW) / 2 + cardW / 2;
    drawSpeciesPair(STARTER_SPECIES[5 + i], startX + i * (cardW + gapX), 104 + cardH + gapY, cardW, cardH, [168, 134, 72]);
  }

  // Bronze divider between Starters and Unlockable Rare/Epic/Legendary companions
  fillRect(f, 44, 344, W - 88, 2, 184, 140, 62, 180);

  // Next 2 rows: 8 Unlockable Rare/Epic/Legendary Companions (4 on row 3, 4 on row 4)
  const rarityBorder = {
    whelpling:     [70, 140, 230],
    murloc:        [70, 140, 230],
    pug:           [70, 140, 230],
    skyborne_bear: [70, 140, 230],
    gnoll:         [70, 140, 230],
    corehound:     [176, 86, 235],
    onyxian:       [176, 86, 235],
    firelord:      [248, 148, 32],
  };
  for (let i = 0; i < 4; i++) {
    const id = UNLOCKABLE_SPECIES[i];
    const totalW = 4 * cardW + 3 * gapX;
    const startX = (W - totalW) / 2 + cardW / 2;
    drawSpeciesPair(id, startX + i * (cardW + gapX), 432, cardW, cardH, rarityBorder[id]);
  }
  for (let i = 0; i < 4; i++) {
    const id = UNLOCKABLE_SPECIES[4 + i];
    const totalW = 4 * cardW + 3 * gapX;
    const startX = (W - totalW) / 2 + cardW / 2;
    drawSpeciesPair(id, startX + i * (cardW + gapX), 432 + cardH + gapY, cardW, cardH, rarityBorder[id]);
  }

  // Divider above all 18 Storybook Eggs
  fillRect(f, 44, 672, W - 88, 2, 184, 140, 62, 180);

  const eggSz = 70;
  const eggStep = 74;
  const eggStartX = Math.round((W - (18 * eggStep - 4)) / 2);
  for (let r = 0; r < 18; r++) {
    blit(f, eggs, 0 * 128 + 2, r * 128 + 2, 124, 124, eggStartX + r * eggStep, 708, eggSz, eggSz);
  }

  writePNG(path.join(GAL_DIR, "02-species-roster.png"), f);
}

// 3. 03-living-world-adventures.gif — Animated 2x2 Storybook shell dioramas
{
  const shellSz = 264;
  const pad = 20;
  const gap = 16;
  const W = pad * 2 + shellSz * 2 + gap;
  const H = pad * 2 + shellSz * 2 + gap;
  const nFrames = 16;
  const delayCs = 15;

  const panels = [
    // Campfire Rested with pulsing golden runes
    {
      finish: "bronze", species: "wolf", stage: "adult", backdrop: "spooky",
      pose: "sit_side", row: 10, petDx: -20, petDy: 4, runePulse: true,
      sceneOverlay: { cell1: 16, cell2: 16, dx: 24, dy: 14, size: 36 },
    },
    // Soaring Flight with dual-wingbeat & flight goggles
    {
      finish: "stormwind", species: "gryphon", stage: "adult", backdrop: "sky",
      pose: "fly_side", row: 11, motion: "soar",
      wornOverlay: { atlas: "overlay", cell: 17, socket: "eyes", size: 22, sideSize: 16 },
    },
    // Engineering Workshop side-profile
    {
      finish: "bronze", species: "clockwork", stage: "adult", backdrop: "inn",
      pose: "work_side", row: 8, petDx: -22, petDy: 4, motion: "chomp",
      sceneOverlay: { cell1: 36, cell2: 42, dx: 24, dy: 14, size: 36 },
    },
    // Coastal Dining on Westfall Coast
    {
      finish: "emerald", species: "murloc", stage: "adult", backdrop: "coastal",
      pose: "work_side", row: 8, petDx: -22, petDy: 4, motion: "chomp",
      sceneOverlay: { cell1: 30, cell2: 30, dx: 25, dy: 18, size: 30 },
    },
  ];

  const frames = [];
  for (let step = 0; step < nFrames; step++) {
    const fr = makeBuf(W, H);
    fillGradV(fr, 0, 0, W, H, [22, 26, 38], [13, 16, 24]);
    drawBronzeBorder(fr, 5, 5, W - 10, H - 10);
    const animFrame = step % 4;
    const elapsed = step * (delayCs / 100);
    panels.forEach((p, i) => {
      const col = i % 2;
      const row = Math.floor(i / 2);
      drawStorybookShell(fr, pad + col * (shellSz + gap), pad + row * (shellSz + gap), shellSz, p, animFrame, elapsed);
    });
    frames.push(fr);
  }
  writeGIF(path.join(GAL_DIR, "03-living-world-adventures.gif"), frames, W, H, delayCs);
}

// 4-7. Live wowlua UI showcase pieces (if --ui-dir is provided)
if (uiDir && fs.existsSync(uiDir)) {
  // 04-wardrobe-and-cosmetics.png: Live Pet Info -> Companion UI + 2x3 Storybook Wearables showcase
  const wardrobePath = path.join(uiDir, "ui_hub_wardrobe.png");
  if (fs.existsSync(wardrobePath)) {
    const uiImg = loadPNG(wardrobePath);
    // Scale UI smoothly to height 760 so the composite sits at a crisp ~16:9 widescreen aspect
    const targetH = 760;
    const uiW = Math.round((uiImg.w * targetH) / uiImg.h);
    const sideW = 472;
    const pad = 22;
    const gap = 22;
    const W = pad * 2 + uiW + gap + sideW;
    const H = pad * 2 + targetH;
    const f = makeBuf(W, H);
    fillGradV(f, 0, 0, W, H, [22, 26, 38], [13, 16, 24]);
    drawBronzeBorder(f, 6, 6, W - 12, H - 12);

    blit(f, uiImg, 0, 0, uiImg.w, uiImg.h, pad, pad, uiW, targetH);

    // Right column: 2x3 Storybook companions wearing unlockable casual & combat gear
    const models = [
      { species: "firelord",  stage: "adult", backdrop: "volcanic", cosmetic: "firelord_helm" },
      { species: "gryphon",   stage: "adult", backdrop: "forest",   cosmetic: "dungeon_crown" },
      { species: "whelpling", stage: "adult", backdrop: "dungeon",  cosmetic: "explorer_goggles" },
      { species: "wolf",      stage: "adult", backdrop: "inn",      cosmetic: "tavern_scarf" },
      { species: "pug",       stage: "adult", backdrop: "coastal",  cosmetic: "brewfest_hat" },
      { species: "ram",       stage: "adult", backdrop: "snow",     cosmetic: "gear_twohand" },
    ];
    const tileW = 224;
    const tileH = 238;
    const tileGap = 22;
    const sx0 = pad + uiW + gap;
    models.forEach((m, i) => {
      const col = i % 2;
      const row = Math.floor(i / 2);
      const tx = sx0 + col * (tileW + tileGap);
      const ty = pad + row * (tileH + tileGap);
      const bg = BACKDROP_CELL[m.backdrop] || [0, 0];
      const clip = { x0: tx + 2, y0: ty + 2, x1: tx + tileW - 2, y1: ty + tileH - 2 };
      blit(f, backdrops, bg[0] * 256 + 2, bg[1] * 256 + 2, 252, 252, tx + 2, ty + 2, tileW - 4, tileH - 4, { clip });
      blitPetWithWearable(
        f,
        m.species,
        m.stage,
        "idle",
        0,
        0,
        tx + tileW / 2,
        ty + tileH / 2 + 12,
        156,
        COSMETIC_DEF[m.cosmetic],
        clip
      );
      drawBronzeBorder(f, tx, ty, tileW, tileH, [186, 144, 66], [42, 32, 20]);
    });

    writePNG(path.join(GAL_DIR, "04-wardrobe-and-cosmetics.png"), f);
  }

  // 05-shell-and-scenery.png
  const shellUiPath = path.join(uiDir, "ui_hub_shell.png");
  if (fs.existsSync(shellUiPath)) {
    matUIScreenshot(shellUiPath, path.join(GAL_DIR, "05-shell-and-scenery.png"), 20);
  }

  // 06-milestones-browser.png
  const milestonesUiPath = path.join(uiDir, "ui_hub_milestones.png");
  if (fs.existsSync(milestonesUiPath)) {
    matUIScreenshot(milestonesUiPath, path.join(GAL_DIR, "06-milestones-browser.png"), 20);
  }

  // 07-companion-daycare.png
  const daycareUiPath = path.join(uiDir, "ui_daycare.png");
  if (fs.existsSync(daycareUiPath)) {
    matUIScreenshot(daycareUiPath, path.join(GAL_DIR, "07-companion-daycare.png"), 20);
  }
}

console.log("Curated Storybook gallery build complete.");
