#!/usr/bin/env node
/**
 * Lossless MPEG-1 Layer III (MP3) gain inspection & adjustment in pure Node.js.
 *
 * Adjusts the 8-bit `global_gain` field in each Layer III granule's side info
 * (1 step = 1.505 dB, matching ISO/IEC 11172-3 / mp3gain) with zero re-encoding
 * and zero external dependencies.
 *
 * Usage:
 *   node addons/Azerotchi/art/mp3_gain.mjs --inspect
 *   node addons/Azerotchi/art/mp3_gain.mjs --db -12
 *   node addons/Azerotchi/art/mp3_gain.mjs --db -12 --only button,campfire
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const MPEG1_L3_BITRATES = [
  0, 32000, 40000, 48000, 56000, 64000, 80000, 96000,
  112000, 128000, 160000, 192000, 224000, 256000, 320000, 0,
];
const MPEG1_SAMPLE_RATES = [44100, 48000, 32000, 0];

export const DB_PER_STEP = 1.505149978319906; // 20 * log10(2^(1/4))

function readBits(buf, byteOffset, bitOffset, bitLen) {
  let val = 0;
  for (let i = 0; i < bitLen; i++) {
    const absBit = bitOffset + i;
    const byteIdx = byteOffset + (absBit >> 3);
    const bitInByte = 7 - (absBit & 7);
    val = (val << 1) | ((buf[byteIdx] >> bitInByte) & 1);
  }
  return val;
}

function writeBits(buf, byteOffset, bitOffset, bitLen, value) {
  for (let i = 0; i < bitLen; i++) {
    const absBit = bitOffset + i;
    const byteIdx = byteOffset + (absBit >> 3);
    const bitInByte = 7 - (absBit & 7);
    const bit = (value >> (bitLen - 1 - i)) & 1;
    if (bit) {
      buf[byteIdx] |= (1 << bitInByte);
    } else {
      buf[byteIdx] &= ~(1 << bitInByte);
    }
  }
}

function skipId3v2(buf) {
  if (buf.length >= 10 && buf[0] === 0x49 && buf[1] === 0x44 && buf[2] === 0x33) {
    const size =
      ((buf[6] & 0x7f) << 21) |
      ((buf[7] & 0x7f) << 14) |
      ((buf[8] & 0x7f) << 7) |
      (buf[9] & 0x7f);
    const footer = (buf[5] & 0x10) ? 10 : 0;
    return 10 + size + footer;
  }
  return 0;
}

/**
 * Walks all MPEG-1 Layer III frames in `buf`.
 * If `stepDelta !== 0`, mutates `buf` in place, adjusting non-zero `global_gain`
 * values by `stepDelta` (clamped to 1..255 so silent granules stay 0).
 */
export function processMp3Buffer(buf, stepDelta = 0) {
  let pos = skipId3v2(buf);
  let frames = 0;
  let activeGranules = 0;
  let sumGain = 0;
  let maxGain = 0;
  let minGain = 255;

  while (pos + 4 <= buf.length) {
    if (buf[pos] !== 0xff || (buf[pos + 1] & 0xe0) !== 0xe0) {
      // Stop at trailing ID3v1 tag ("TAG")
      if (buf[pos] === 0x54 && buf[pos + 1] === 0x41 && buf[pos + 2] === 0x47) {
        break;
      }
      pos++;
      continue;
    }

    const b1 = buf[pos + 1];
    const b2 = buf[pos + 2];
    const b3 = buf[pos + 3];

    const version = (b1 >> 3) & 0x03; // 3 = MPEG-1
    const layer = (b1 >> 1) & 0x03;   // 1 = Layer III
    const noCrc = b1 & 0x01;
    const bitrateIdx = (b2 >> 4) & 0x0f;
    const sampleRateIdx = (b2 >> 2) & 0x03;
    const padding = (b2 >> 1) & 0x01;
    const channelMode = (b3 >> 6) & 0x03; // 3 = Mono

    if (version !== 3 || layer !== 1 || bitrateIdx === 0 || bitrateIdx === 15 || sampleRateIdx === 3) {
      pos++;
      continue;
    }

    const bitrate = MPEG1_L3_BITRATES[bitrateIdx];
    const sampleRate = MPEG1_SAMPLE_RATES[sampleRateIdx];
    const frameLen = Math.floor((144 * bitrate) / sampleRate) + padding;
    if (frameLen < 24 || pos + frameLen > buf.length) {
      break;
    }

    const sideInfoOffset = pos + 4 + (noCrc ? 0 : 2);
    const isMono = channelMode === 3;
    const gainBitOffsets = isMono ? [39, 98] : [41, 100, 159, 218];

    for (const bitOff of gainBitOffsets) {
      const cur = readBits(buf, sideInfoOffset, bitOff, 8);
      if (cur > 0) {
        let next = cur;
        if (stepDelta !== 0) {
          next = Math.max(1, Math.min(255, cur + stepDelta));
          writeBits(buf, sideInfoOffset, bitOff, 8, next);
        }
        activeGranules++;
        sumGain += next;
        if (next > maxGain) maxGain = next;
        if (next < minGain) minGain = next;
      }
    }

    frames++;
    pos += frameLen;
  }

  return {
    frames,
    activeGranules,
    avgGain: activeGranules > 0 ? sumGain / activeGranules : 0,
    minGain: activeGranules > 0 ? minGain : 0,
    maxGain,
  };
}

/**
 * Losslessly attenuates or boosts an MP3 Buffer by `deltaDb` decibels.
 */
export function adjustMp3GainDb(buf, deltaDb) {
  const steps = Math.round(deltaDb / DB_PER_STEP);
  return {
    steps,
    actualDb: steps * DB_PER_STEP,
    stats: processMp3Buffer(buf, steps),
  };
}

// CLI entry point
const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const args = process.argv.slice(2);
  const inspectOnly = args.includes("--inspect");
  const dbIdx = args.indexOf("--db");
  const deltaDb = dbIdx >= 0 ? Number(args[dbIdx + 1]) : 0;
  const onlyIdx = args.indexOf("--only");
  const onlySet = onlyIdx >= 0
    ? new Set(String(args[onlyIdx + 1] || "").split(",").map((s) => s.trim()).filter(Boolean))
    : null;

  const soundsDir = path.resolve("addons/Azerotchi/src/Sounds");
  const speciesDir = path.resolve("addons/Azerotchi/src/Species");
  const entries = [];
  if (fs.existsSync(soundsDir)) {
    for (const f of fs.readdirSync(soundsDir).filter((x) => x.endsWith(".mp3")).sort()) {
      entries.push({ id: f.replace(/\.mp3$/i, ""), label: f, full: path.join(soundsDir, f) });
    }
  }
  if (fs.existsSync(speciesDir)) {
    for (const sp of fs.readdirSync(speciesDir).sort()) {
      const spPath = path.join(speciesDir, sp);
      if (!fs.statSync(spPath).isDirectory()) continue;
      for (const f of fs.readdirSync(spPath).filter((x) => x.endsWith(".mp3")).sort()) {
        const mood = f.replace(/^voice_|\.mp3$/gi, "");
        entries.push({ id: `voice_${sp}_${mood}`, label: `Species/${sp}/${f}`, full: path.join(spPath, f) });
      }
    }
  }

  const targets = onlySet
    ? entries.filter((e) => onlySet.has(e.id))
    : entries;

  if (!inspectOnly && (!Number.isFinite(deltaDb) || deltaDb === 0)) {
    console.error("Usage: node mp3_gain.mjs --inspect | --db <dB> [--only id1,id2]");
    process.exit(1);
  }

  const steps = inspectOnly ? 0 : Math.round(deltaDb / DB_PER_STEP);
  if (!inspectOnly) {
    console.log(`Adjusting ${targets.length} MP3 file(s) by ${steps} steps (${(steps * DB_PER_STEP).toFixed(2)} dB)...`);
  }

  for (const entry of targets) {
    const buf = fs.readFileSync(entry.full);
    const stats = processMp3Buffer(buf, steps);
    if (!inspectOnly) {
      fs.writeFileSync(entry.full, buf);
    }
    console.log(
      `  ${entry.label.padEnd(36)} frames=${String(stats.frames).padStart(3)}  avg=${stats.avgGain.toFixed(1).padStart(5)}  max=${String(stats.maxGain).padStart(3)}`
    );
  }
}
