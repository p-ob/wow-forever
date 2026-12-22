import fs from "node:fs";
import path from "node:path";

const OUT = path.resolve("addons/Azerotchi/src/Textures/daycare_playpen.tga");
const W = 256;
const H = 64;
const ART_W = 224; // Exact 2.0x integer pixel scale for the 448x128 playpen!

const rgba = new Uint8Array(W * H * 4);

function px(x, y, r, g, b, a = 255) {
  x = Math.floor(x);
  y = Math.floor(y);
  if (x < 0 || x >= W || y < 0 || y >= H) return;
  const i = (y * W + x) * 4;
  if (a < 255) {
    const al = a / 255;
    rgba[i + 0] = Math.round(r * al + rgba[i + 0] * (1 - al));
    rgba[i + 1] = Math.round(g * al + rgba[i + 1] * (1 - al));
    rgba[i + 2] = Math.round(b * al + rgba[i + 2] * (1 - al));
    rgba[i + 3] = 255;
  } else {
    rgba[i + 0] = r;
    rgba[i + 1] = g;
    rgba[i + 2] = b;
    rgba[i + 3] = 255;
  }
}

function rect(x, y, w, h, r, g, b, a = 255) {
  for (let yy = y; yy < y + h; yy++) {
    for (let xx = x; xx < x + w; xx++) {
      px(xx, yy, r, g, b, a);
    }
  }
}

function drawCloud(cx, cy, size) {
  const puffs = size === 2
    ? [[-7, 1, 5, 3], [-2, -1, 7, 4], [4, 0, 6, 3], [8, 1, 4, 2]]
    : [[-4, 1, 4, 2], [-1, -1, 5, 3], [3, 0, 4, 2]];
  // Soft shadow underside
  for (const [dx, dy, pw, ph] of puffs) {
    rect(cx + dx, cy + dy + 1, pw, ph, 214, 232, 248);
  }
  // Bright white top
  for (const [dx, dy, pw, ph] of puffs) {
    rect(cx + dx, cy + dy, pw, Math.max(1, ph - 1), 246, 250, 255);
  }
}

function drawPine(cx, baseY, h) {
  // Trunk
  rect(cx - 1, baseY - 3, 2, 4, 92, 60, 34);
  rect(cx, baseY - 3, 1, 4, 72, 46, 26);
  // 3 crisp foliage tiers
  const tiers = [
    { dy: 4, w: Math.round(h * 0.65), th: 4 },
    { dy: 8, w: Math.round(h * 0.50), th: 4 },
    { dy: 12, w: Math.round(h * 0.32), th: 4 },
  ];
  for (const t of tiers) {
    for (let row = 0; row < t.th; row++) {
      const half = Math.max(1, Math.round((t.w * (t.th - row)) / (t.th * 1.4)));
      const y = baseY - t.dy - row;
      for (let x = cx - half; x <= cx + half; x++) {
        const shaded = x > cx;
        px(x, y, shaded ? 34 : 46, shaded ? 90 : 114, shaded ? 44 : 54);
      }
    }
  }
  px(cx, baseY - 16, 54, 126, 62);
}

function drawCottage(x, baseY) {
  // Chimney + gentle smoke puff
  rect(x + 17, baseY - 17, 3, 6, 122, 114, 108);
  px(x + 18, baseY - 19, 236, 240, 246, 180);
  px(x + 19, baseY - 21, 236, 240, 246, 120);

  // Cream plaster walls with dark timber framing
  rect(x + 2, baseY - 10, 18, 10, 224, 206, 174);
  rect(x + 2, baseY - 10, 1, 10, 104, 70, 40);
  rect(x + 19, baseY - 10, 1, 10, 86, 56, 32);
  rect(x + 2, baseY - 1, 18, 1, 96, 66, 38);

  // Warm pitched roof (Elwynn red-terracotta shingles)
  for (let row = 0; row < 7; row++) {
    const pad = row;
    const rw = 22 - pad * 2;
    if (rw <= 0) break;
    const ry = baseY - 10 - row;
    for (let xx = 0; xx < rw; xx++) {
      const highlight = (row % 2 === 0);
      px(x + pad + xx, ry, highlight ? 176 : 152, highlight ? 66 : 52, highlight ? 48 : 40);
    }
  }
  // Roof ridge trim
  rect(x + 6, baseY - 17, 10, 1, 198, 86, 62);

  // Arched wooden door
  rect(x + 5, baseY - 6, 4, 6, 118, 76, 42);
  rect(x + 6, baseY - 7, 2, 1, 118, 76, 42);
  px(x + 8, baseY - 3, 236, 196, 78); // brass knob

  // Cozy glowing window
  rect(x + 12, baseY - 7, 5, 4, 92, 60, 34);
  rect(x + 13, baseY - 6, 3, 2, 255, 220, 118);
  px(x + 14, baseY - 6, 255, 242, 180);
}

function drawFlower(x, y, r, g, b) {
  px(x, y + 1, 48, 128, 46); // tiny stem
  px(x - 1, y, r, g, b);
  px(x + 1, y, r, g, b);
  px(x, y - 1, r, g, b);
  px(x, y, 255, 224, 96); // sunny yellow center
}

// 1. Sky gradient (y = 0..38)
for (let y = 0; y < 39; y++) {
  const t = y / 38;
  const r = Math.round(98 + t * 52);
  const g = Math.round(166 + t * 44);
  const b = Math.round(230 + t * 18);
  rect(0, y, W, 1, r, g, b);
}

// 2. Crisp pixel clouds
drawCloud(48, 16, 2);
drawCloud(128, 14, 1);
drawCloud(186, 17, 2);

// 3. Soft distant rolling hills (y = 26..40)
for (let x = 0; x < W; x++) {
  const hill1 = 33 + Math.round(Math.sin(x * 0.032) * 3.5 + Math.cos(x * 0.017) * 2);
  for (let y = hill1; y < 41; y++) {
    px(x, y, 74, 138, 66);
  }
  const hill2 = 36 + Math.round(Math.sin(x * 0.045 + 1.8) * 2.5);
  for (let y = hill2; y < 42; y++) {
    px(x, y, 64, 124, 58);
  }
}

// 4. Pine trees + cozy Daycare cottage along the meadow back edge
drawPine(8, 39, 14);
drawCottage(16, 39);
drawPine(52, 39, 15);
drawPine(64, 40, 12);
drawPine(112, 39, 13);
drawPine(154, 40, 15);
drawPine(167, 39, 12);
drawPine(208, 39, 16);

// 5. Lush 2-band meadow grass (y = 39..63)
rect(0, 39, W, 5, 92, 164, 70);
rect(0, 44, W, 11, 78, 148, 62);
rect(0, 55, W, 9, 64, 130, 52);

// Subtle sunlit grass highlight blades
const tufts = [14, 34, 62, 88, 108, 136, 164, 194, 212];
for (const tx of tufts) {
  px(tx, 46, 104, 178, 78);
  px(tx + 1, 47, 104, 178, 78);
  px(tx + 10, 57, 84, 152, 64);
}

// 6. Cozy wooden split-rail playpen fence across horizon (y = 36..41)
rect(0, 37, W, 1, 146, 106, 62);
rect(0, 38, W, 1, 114, 80, 46);
rect(0, 40, W, 1, 136, 98, 56);
for (let fx = 4; fx < W; fx += 14) {
  rect(fx, 35, 2, 7, 156, 114, 68);
  rect(fx + 1, 35, 1, 7, 112, 78, 44);
  px(fx, 35, 182, 140, 90);
}

// 7. Cute playpen props on far right (water bowl + red toy ball)
rect(188, 43, 8, 3, 124, 92, 58);
rect(189, 43, 6, 1, 116, 192, 236);
px(191, 43, 186, 232, 255);
// Little red ball
rect(202, 45, 3, 3, 214, 68, 58);
px(202, 45, 248, 146, 128);

// 8. Crisp 1:1 wildflowers (pink, sky-blue, buttercup)
drawFlower(28, 52, 244, 132, 168);
drawFlower(82, 49, 136, 206, 248);
drawFlower(142, 54, 252, 244, 236);
drawFlower(176, 50, 244, 132, 168);
drawFlower(214, 56, 136, 206, 248);

// Pad columns 224..255 by clamping column 223 so linear/clamp edges stay clean
for (let y = 0; y < H; y++) {
  const srcI = (y * W + (ART_W - 1)) * 4;
  for (let x = ART_W; x < W; x++) {
    const dstI = (y * W + x) * 4;
    rgba[dstI + 0] = rgba[srcI + 0];
    rgba[dstI + 1] = rgba[srcI + 1];
    rgba[dstI + 2] = rgba[srcI + 2];
    rgba[dstI + 3] = 255;
  }
}

// Write uncompressed 32-bit top-origin TGA
const header = Buffer.alloc(18);
header[2] = 2; // uncompressed true-color
header.writeUInt16LE(W, 12);
header.writeUInt16LE(H, 14);
header[16] = 32;
header[17] = 0x28; // top-left origin + 8-bit alpha

const body = Buffer.alloc(W * H * 4);
for (let i = 0; i < W * H; i++) {
  body[i * 4 + 0] = rgba[i * 4 + 2]; // B
  body[i * 4 + 1] = rgba[i * 4 + 1]; // G
  body[i * 4 + 2] = rgba[i * 4 + 0]; // R
  body[i * 4 + 3] = rgba[i * 4 + 3]; // A
}

fs.writeFileSync(OUT, Buffer.concat([header, body]));
console.log("Generated:", OUT, `${W}x${H} (art region ${ART_W}x${H})`);
