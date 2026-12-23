#!/usr/bin/env node
/**
 * Generates high-resolution embossed metallic care-button glyphs + circular hover glow
 * for Azerotchi's 3D sculpted heirloom shells.
 *
 * Output: addons/Azerotchi/src/Textures/shell_buttons.tga (256x64, 4 cells of 64x64, LINEAR)
 *   Cell 0 (0..63):    Feed / Snack (roast drumstick)
 *   Cell 1 (64..127):  Pet / Mood   (sculpted heart)
 *   Cell 2 (128..191): Nap / Energy (crescent moon + Z)
 *   Cell 3 (192..255): Circular hover glow disc
 *
 * Glyphs are rendered in bright neutral silver-white with 3D top-left bevel lighting
 * and a dark recessed engraving shadow so SetVertexColor() tints the metalwork cleanly
 * per shell finish while preserving high-contrast dark separation on every gem color.
 *
 * Usage:
 *   node addons/Azerotchi/art/generate_shell_buttons.mjs
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const TEX_DIR = path.resolve(__dirname, "..", "src", "Textures");
fs.mkdirSync(TEX_DIR, { recursive: true });

const CELL = 64;
const COLS = 4;
const W = CELL * COLS;
const H = CELL;

const clamp = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v);
const smoothstep = (e0, e1, x) => {
  const t = clamp((x - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
};

// 2D SDF primitives (all coordinates in normalized [-1, 1] cell space)
function sdCircle(px, py, cx, cy, r) {
  return Math.hypot(px - cx, py - cy) - r;
}

function sdCapsule(px, py, ax, ay, bx, by, r) {
  const pax = px - ax;
  const pay = py - ay;
  const bax = bx - ax;
  const bay = by - ay;
  const h = clamp((pax * bax + pay * bay) / (bax * bax + bay * bay + 1e-9), 0, 1);
  return Math.hypot(pax - bax * h, pay - bay * h) - r;
}

function sdEllipseApprox(px, py, cx, cy, rx, ry, angleRad = 0) {
  const dx = px - cx;
  const dy = py - cy;
  const c = Math.cos(-angleRad);
  const s = Math.sin(-angleRad);
  const lx = dx * c - dy * s;
  const ly = dx * s + dy * c;
  const nx = lx / rx;
  const ny = ly / ry;
  const k0 = Math.hypot(nx, ny);
  if (k0 < 1e-6) return -Math.min(rx, ry);
  const k1 = Math.hypot(lx / (rx * rx), ly / (ry * ry));
  return (k0 * (k0 - 1.0)) / k1;
}

function smin(a, b, k) {
  const h = clamp(0.5 + (0.5 * (b - a)) / k, 0, 1);
  return b * (1 - h) + a * h - k * h * (1 - h);
}

// ---------------------------------------------------------------------------
// Glyph SDFs (negative = inside, positive = outside)
// ---------------------------------------------------------------------------

// Cell 0: Roast Drumstick (bold angled meat haunch + bone shaft + twin knuckles)
function sdfSnack(x, y) {
  // Plump meat haunch in upper-right
  const meatMain = sdEllipseApprox(x, y, 0.16, -0.16, 0.42, 0.30, -0.78);
  const meatTaper = sdCapsule(x, y, 0.10, -0.10, -0.14, 0.14, 0.16);
  const meat = smin(meatMain, meatTaper, 0.12);

  // Bone shaft extending down-left
  const shaft = sdCapsule(x, y, -0.10, 0.10, -0.45, 0.45, 0.085);

  // Twin bone knuckles at the bottom-left end
  const knuckleA = sdCircle(x, y, -0.54, 0.38, 0.125);
  const knuckleB = sdCircle(x, y, -0.38, 0.54, 0.125);
  const bone = Math.min(shaft, smin(knuckleA, knuckleB, 0.04));

  return Math.min(meat, bone);
}

// Cell 1: Sculpted Heart (classic plump heirloom silhouette)
function sdfHeart(x, y) {
  // Flip Y so top lobes are at negative Y (up in image space), scaled & optically centered
  const s = 0.96;
  let px = Math.abs(x) * s;
  let py = (-y + 0.56) * s;
  if (px + py > 1.0) {
    return (Math.hypot(px - 0.25, py - 0.75) - Math.SQRT2 / 4.0) / s;
  }
  const d1 = (px - 0.0) * (px - 0.0) + (py - 1.0) * (py - 1.0);
  const m = 0.5 * Math.max(px + py, 0.0);
  const d2 = (px - m) * (px - m) + (py - m) * (py - m);
  return (Math.sqrt(Math.min(d1, d2)) * Math.sign(px - py)) / s;
}

// Cell 2: Crescent Moon + crisp Z (cozy Nap emblem)
function sdfNap(x, y) {
  // Crescent moon on the left/bottom
  const outerMoon = sdCircle(x, y, -0.10, 0.04, 0.56);
  const innerCut = sdCircle(x, y, 0.16, -0.12, 0.47);
  const moon = Math.max(outerMoon, -innerCut);

  // Bold Z nestled in the upper-right curve
  const zx0 = 0.15;
  const zx1 = 0.56;
  const zy0 = -0.52;
  const zy1 = -0.10;
  const stroke = 0.072;
  const zTop = sdCapsule(x, y, zx0, zy0, zx1, zy0, stroke);
  const zDiag = sdCapsule(x, y, zx1, zy0, zx0, zy1, stroke);
  const zBot = sdCapsule(x, y, zx0, zy1, zx1, zy1, stroke);
  const letterZ = Math.min(zTop, Math.min(zDiag, zBot));

  return Math.min(moon, letterZ);
}

// ---------------------------------------------------------------------------
// Embossed Metallic Renderer (4x4 supersampling + analytical bevel normal)
// ---------------------------------------------------------------------------

function renderMetallicGlyph(rgba, cellIndex, sdf) {
  const ox = cellIndex * CELL;
  const SAMPLES = 4;
  const eps = 0.014;
  // Soft top-left key light matching the 3D shell lighting
  const lx = -0.58;
  const ly = -0.68;
  const lz = 0.45;
  const lLen = Math.hypot(lx, ly, lz);
  const Lx = lx / lLen;
  const Ly = ly / lLen;
  const Lz = lz / lLen;

  for (let py = 0; py < CELL; py++) {
    for (let px = 0; px < CELL; px++) {
      let accR = 0;
      let accG = 0;
      let accB = 0;
      let accA = 0;

      for (let sy = 0; sy < SAMPLES; sy++) {
        for (let sx = 0; sx < SAMPLES; sx++) {
          const u = ((px + (sx + 0.5) / SAMPLES) / CELL) * 2 - 1;
          const v = ((py + (sy + 0.5) / SAMPLES) / CELL) * 2 - 1;

          // 1. Dark recessed engraving bed / drop shadow (offset slightly down-right + tight halo)
          const dCenter = sdf(u, v);
          const dShadow = sdf(u - 0.055, v - 0.075);
          const shadowHalo = (1 - smoothstep(0.0, 0.15, dCenter)) * 0.78;
          const dropShadow = (1 - smoothstep(-0.02, 0.16, dShadow)) * 0.88;
          const bgShadowA = clamp(Math.max(shadowHalo, dropShadow), 0, 0.92);

          // Base layer: very dark warm charcoal shadow (stays dark under SetVertexColor)
          let r = 10;
          let g = 8;
          let b = 6;
          let a = bgShadowA;

          // 2. Metallic embossed glyph body
          const fillAlpha = 1 - smoothstep(-0.022, 0.018, dCenter);
          if (fillAlpha > 0.001) {
            // Analytical gradient of SDF for 3D pillowed bevel normal
            const gx = (sdf(u + eps, v) - sdf(u - eps, v)) / (2 * eps);
            const gy = (sdf(u, v + eps) - sdf(u, v - eps)) / (2 * eps);
            const gLen = Math.hypot(gx, gy) + 1e-6;

            // Dome profile: steeper bevel near the edge, gently domed across the face
            const depth = clamp(-dCenter / 0.20, 0, 1);
            const bevelStrength = 1.0 - smoothstep(0.0, 1.0, depth);
            const slope = 0.25 + bevelStrength * 0.95;

            let nx = (gx / gLen) * slope;
            let ny = (gy / gLen) * slope;
            let nz = 1.0;
            const nLen = Math.hypot(nx, ny, nz);
            nx /= nLen;
            ny /= nLen;
            nz /= nLen;

            // Diffuse + metallic specular highlight + subtle vertical sheen
            const ndotl = clamp(nx * Lx + ny * Ly + nz * Lz, 0, 1);
            const hx = Lx;
            const hy = Ly;
            const hz = Lz + 1.0;
            const hLen = Math.hypot(hx, hy, hz);
            const ndoth = clamp(nx * (hx / hLen) + ny * (hy / hLen) + nz * (hz / hLen), 0, 1);
            const spec = Math.pow(ndoth, 10) * 0.42;

            // Keep luminance bright (165..255) so SetVertexColor produces vivid, gleaming metal
            const topSheen = (1 - clamp((v + 0.7) / 1.4, 0, 1)) * 0.08;
            const edgeCrisp = (1 - smoothstep(0.0, 0.14, -dCenter)) * 0.10;
            const lum = clamp(0.62 + ndotl * 0.34 + spec + topSheen - edgeCrisp * (1 - ndotl), 0.56, 1.0);

            // Slight warm-to-cool metallic highlight progression (white at specular peaks)
            const mr = clamp(Math.round(lum * 255), 0, 255);
            const mg = clamp(Math.round(lum * 253), 0, 255);
            const mb = clamp(Math.round(lum * 248), 0, 255);

            // Alpha-composite metal over shadow
            const outA = fillAlpha + a * (1 - fillAlpha);
            if (outA > 0) {
              r = (mr * fillAlpha + r * a * (1 - fillAlpha)) / outA;
              g = (mg * fillAlpha + g * a * (1 - fillAlpha)) / outA;
              b = (mb * fillAlpha + b * a * (1 - fillAlpha)) / outA;
              a = outA;
            }
          }

          accR += r * a;
          accG += g * a;
          accB += b * a;
          accA += a;
        }
      }

      const n = SAMPLES * SAMPLES;
      const outA = accA / n;
      const idx = (py * W + (ox + px)) * 4;
      if (outA > 0.001) {
        rgba[idx] = clamp(Math.round(accR / accA), 0, 255);
        rgba[idx + 1] = clamp(Math.round(accG / accA), 0, 255);
        rgba[idx + 2] = clamp(Math.round(accB / accA), 0, 255);
        rgba[idx + 3] = clamp(Math.round(outA * 255), 0, 255);
      }
    }
  }
}

// Cell 3: Soft circular radial glow for round gem button hover highlight
function renderCircularHighlight(rgba, cellIndex) {
  const ox = cellIndex * CELL;
  for (let py = 0; py < CELL; py++) {
    for (let px = 0; px < CELL; px++) {
      const u = ((px + 0.5) / CELL) * 2 - 1;
      const v = ((py + 0.5) / CELL) * 2 - 1;
      const r = Math.hypot(u, v);
      // Soft radial glow with crisp circular fade inside the bezel rim
      const core = (1 - smoothstep(0.0, 0.88, r)) * 0.65;
      const rim = smoothstep(0.55, 0.78, r) * (1 - smoothstep(0.78, 0.92, r)) * 0.45;
      const alpha = clamp(core + rim, 0, 1);
      const idx = (py * W + (ox + px)) * 4;
      rgba[idx] = 255;
      rgba[idx + 1] = 255;
      rgba[idx + 2] = 255;
      rgba[idx + 3] = Math.round(alpha * 255);
    }
  }
}

function writeTGA(filePath, width, height, rgba) {
  const header = Buffer.alloc(18, 0);
  header[2] = 2; // uncompressed true-color
  header.writeUInt16LE(width, 12);
  header.writeUInt16LE(height, 14);
  header[16] = 32; // 32-bit BGRA
  header[17] = 8; // 8 alpha bits, bottom-left origin (WoW TGA standard)

  const body = Buffer.alloc(width * height * 4);
  for (let y = 0; y < height; y++) {
    const srcY = height - 1 - y;
    for (let x = 0; x < width; x++) {
      const s = (srcY * width + x) * 4;
      const d = (y * width + x) * 4;
      body[d] = rgba[s + 2];     // B
      body[d + 1] = rgba[s + 1]; // G
      body[d + 2] = rgba[s];     // R
      body[d + 3] = rgba[s + 3]; // A
    }
  }
  fs.writeFileSync(filePath, Buffer.concat([header, body]));
}

const rgba = new Uint8Array(W * H * 4);
renderMetallicGlyph(rgba, 0, sdfSnack);
renderMetallicGlyph(rgba, 1, sdfHeart);
renderMetallicGlyph(rgba, 2, sdfNap);
renderCircularHighlight(rgba, 3);

const outPath = path.join(TEX_DIR, "shell_buttons.tga");
writeTGA(outPath, W, H, rgba);
console.log(`Wrote ${path.relative(process.cwd(), outPath)} (${W}x${H})`);
