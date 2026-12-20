#!/usr/bin/env node
/**
 * Procedural cozy retro-pixel SFX & per-species voice generator for Azerotchi.
 * Generates 16-bit mono 22050 Hz PCM .wav clips under addons/Azerotchi/src/Sounds/
 * (natively playable via WoW's PlaySoundFile with zero external dependencies).
 *
 * Usage:
 *   node addons/Azerotchi/art/generate_sounds.mjs
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SOUND_DIR = path.resolve(__dirname, "..", "src", "Sounds");
fs.mkdirSync(SOUND_DIR, { recursive: true });

const SAMPLE_RATE = 22050;
const TWO_PI = Math.PI * 2;

// Deterministic PRNG for soft ember / bubble noise
let seed = 1337;
function rand() {
  seed = (seed * 16807) % 2147483647;
  return (seed / 2147483647) * 2 - 1;
}

// Waveforms
function sine(p) { return Math.sin(TWO_PI * p); }
function tri(p) { const x = p - Math.floor(p); return 4 * Math.abs(x - 0.5) - 1; }
function softSquare(p) { return Math.tanh(2.2 * Math.sin(TWO_PI * p)); }
function warmSaw(p) {
  const x = p - Math.floor(p);
  return 0.65 * (2 * x - 1) + 0.35 * Math.sin(TWO_PI * p);
}

function envADSR(t, dur, a = 0.015, d = 0.06, s = 0.65, r = 0.08) {
  if (t < 0 || t >= dur) return 0;
  if (t < a) return t / a;
  const relStart = Math.max(a, dur - r);
  if (t >= relStart) {
    const k = (dur - t) / Math.max(0.001, dur - relStart);
    return s * k;
  }
  if (t < a + d) {
    const k = (t - a) / d;
    return 1 - (1 - s) * k;
  }
  return s;
}

function synth(durationSec, sampleFn) {
  const n = Math.floor(durationSec * SAMPLE_RATE);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / SAMPLE_RATE;
    out[i] = sampleFn(t, durationSec, i);
  }
  // Gentle fade-in/out to prevent clicks + soft peak limiting
  const fade = Math.min(Math.floor(0.008 * SAMPLE_RATE), Math.floor(n / 4));
  for (let i = 0; i < fade; i++) {
    out[i] *= i / fade;
    out[n - 1 - i] *= i / fade;
  }
  let peak = 0;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(out[i]));
  const gain = peak > 0.001 ? Math.min(0.68 / peak, 1.0) : 1.0;
  for (let i = 0; i < n; i++) out[i] *= gain;
  return out;
}

function mixNotes(durationSec, notes) {
  const n = Math.floor(durationSec * SAMPLE_RATE);
  const out = new Float32Array(n);
  for (const note of notes) {
    const startIdx = Math.floor((note.start || 0) * SAMPLE_RATE);
    const len = Math.floor(note.dur * SAMPLE_RATE);
    const wave = note.wave || tri;
    const vol = note.vol ?? 0.5;
    let phase = 0;
    for (let i = 0; i < len && startIdx + i < n; i++) {
      const t = i / SAMPLE_RATE;
      const frac = t / note.dur;
      const freq = note.f0 + ((note.f1 ?? note.f0) - note.f0) * frac
        + (note.vibAmp ? Math.sin(TWO_PI * (note.vibHz || 14) * t) * note.vibAmp : 0);
      phase += freq / SAMPLE_RATE;
      const e = envADSR(t, note.dur, note.a ?? 0.01, note.d ?? 0.05, note.s ?? 0.55, note.r ?? 0.07);
      const noise = note.noise ? rand() * note.noise * e : 0;
      out[startIdx + i] += (wave(phase) * vol * e) + noise;
    }
  }
  let peak = 0;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(out[i]));
  const gain = peak > 0.001 ? Math.min(0.65 / peak, 1.0) : 1.0;
  for (let i = 0; i < n; i++) out[i] *= gain;
  return out;
}

function writeWAV(fileName, samples) {
  const numSamples = samples.length;
  const dataBytes = numSamples * 2;
  const buf = Buffer.alloc(44 + dataBytes);
  buf.write("RIFF", 0, "ascii");
  buf.writeUInt32LE(36 + dataBytes, 4);
  buf.write("WAVE", 8, "ascii");
  buf.write("fmt ", 12, "ascii");
  buf.writeUInt32LE(16, 16); // PCM chunk size
  buf.writeUInt16LE(1, 20);  // PCM format
  buf.writeUInt16LE(1, 22);  // mono
  buf.writeUInt32LE(SAMPLE_RATE, 24);
  buf.writeUInt32LE(SAMPLE_RATE * 2, 28);
  buf.writeUInt16LE(2, 32);
  buf.writeUInt16LE(16, 34);
  buf.write("data", 36, "ascii");
  buf.writeUInt32LE(dataBytes, 40);
  for (let i = 0; i < numSamples; i++) {
    const s = Math.max(-1, Math.min(1, samples[i]));
    buf.writeInt16LE(Math.round(s * 32767), 44 + i * 2);
  }
  const outPath = path.join(SOUND_DIR, fileName);
  fs.writeFileSync(outPath, buf);
  console.log(`  Wrote ${path.relative(process.cwd(), outPath)} (${(buf.length / 1024).toFixed(1)} KB)`);
}

// ---------------------------------------------------------------------------
// 1. Shared Cozy Care & Milestone Cues (8 clips)
// ---------------------------------------------------------------------------
console.log("Generating Azerotchi cozy retro-pixel SFX...");

writeWAV("button.wav", mixNotes(0.085, [
  { start: 0, dur: 0.075, f0: 660, f1: 880, wave: tri, vol: 0.45, a: 0.005, r: 0.04 },
]));

writeWAV("eat.wav", mixNotes(0.28, [
  { start: 0.00, dur: 0.09, f0: 360, f1: 540, wave: tri, vol: 0.55, a: 0.008, r: 0.04 },
  { start: 0.13, dur: 0.11, f0: 440, f1: 680, wave: tri, vol: 0.60, a: 0.008, r: 0.05 },
]));

writeWAV("drink.wav", mixNotes(0.32, [
  { start: 0.00, dur: 0.11, f0: 380, f1: 720, wave: sine, vol: 0.55, a: 0.01, r: 0.04 },
  { start: 0.14, dur: 0.14, f0: 480, f1: 920, wave: sine, vol: 0.58, a: 0.01, r: 0.05 },
]));

writeWAV("nap.wav", mixNotes(0.48, [
  { start: 0.00, dur: 0.22, f0: 587.3, f1: 587.3, wave: sine, vol: 0.48, a: 0.02, r: 0.12 },
  { start: 0.18, dur: 0.28, f0: 440.0, f1: 432.0, wave: sine, vol: 0.45, a: 0.02, r: 0.16 },
]));

writeWAV("hop.wav", mixNotes(0.20, [
  { start: 0.00, dur: 0.18, f0: 340, f1: 780, wave: tri, vol: 0.50, a: 0.008, r: 0.07 },
]));

writeWAV("sick.wav", mixNotes(0.38, [
  { start: 0.00, dur: 0.34, f0: 310, f1: 210, wave: warmSaw, vibHz: 11, vibAmp: 22, vol: 0.42, a: 0.02, r: 0.12 },
]));

writeWAV("celebrate.wav", mixNotes(0.48, [
  { start: 0.00, dur: 0.14, f0: 523.3, wave: tri, vol: 0.50, r: 0.06 }, // C5
  { start: 0.11, dur: 0.14, f0: 659.3, wave: tri, vol: 0.52, r: 0.06 }, // E5
  { start: 0.22, dur: 0.24, f0: 784.0, wave: tri, vol: 0.58, r: 0.12 }, // G5
]));

writeWAV("fanfare.wav", mixNotes(0.84, [
  { start: 0.00, dur: 0.13, f0: 523.3, wave: tri, vol: 0.50, r: 0.05 },  // C5
  { start: 0.10, dur: 0.13, f0: 659.3, wave: tri, vol: 0.52, r: 0.05 },  // E5
  { start: 0.20, dur: 0.14, f0: 784.0, wave: tri, vol: 0.55, r: 0.05 },  // G5
  { start: 0.31, dur: 0.15, f0: 987.8, wave: tri, vol: 0.55, r: 0.06 },  // B5
  { start: 0.43, dur: 0.38, f0: 1046.5, wave: tri, vol: 0.62, r: 0.20 }, // C6
  { start: 0.43, dur: 0.36, f0: 523.3, wave: sine, vol: 0.32, r: 0.18 }, // Warm C5 harmony
]));

// ---------------------------------------------------------------------------
// 2. Egg Voice + 5 Starter Species x 3 Mood Variations (happy / sad / grumpy)
// ---------------------------------------------------------------------------

writeWAV("voice_egg.wav", mixNotes(0.34, [
  { start: 0.00, dur: 0.16, f0: 880, f1: 1175, wave: sine, vol: 0.45, r: 0.08 },
  { start: 0.12, dur: 0.20, f0: 1318, f1: 1568, wave: sine, vol: 0.42, r: 0.12 },
]));

// Gryphon: bright feathered bird-of-prey trill
writeWAV("voice_gryphon_happy.wav", mixNotes(0.30, [
  { start: 0.00, dur: 0.12, f0: 820, f1: 1240, wave: tri, vibHz: 26, vibAmp: 45, vol: 0.55, r: 0.05 },
  { start: 0.13, dur: 0.15, f0: 980, f1: 1420, wave: tri, vibHz: 24, vibAmp: 35, vol: 0.58, r: 0.07 },
]));
writeWAV("voice_gryphon_sad.wav", mixNotes(0.34, [
  { start: 0.00, dur: 0.30, f0: 920, f1: 520, wave: tri, vibHz: 16, vibAmp: 25, vol: 0.48, r: 0.12 },
]));
writeWAV("voice_gryphon_grumpy.wav", mixNotes(0.24, [
  { start: 0.00, dur: 0.10, f0: 540, f1: 420, wave: softSquare, vol: 0.45, r: 0.04 },
  { start: 0.11, dur: 0.11, f0: 460, f1: 350, wave: softSquare, vol: 0.48, r: 0.05 },
]));

// Wyvern: warm lion-winged purr-chirp
writeWAV("voice_wyvern_happy.wav", mixNotes(0.32, [
  { start: 0.00, dur: 0.14, f0: 420, f1: 640, wave: warmSaw, vibHz: 20, vibAmp: 18, vol: 0.50, r: 0.06 },
  { start: 0.14, dur: 0.16, f0: 520, f1: 760, wave: tri, vibHz: 18, vibAmp: 20, vol: 0.52, r: 0.08 },
]));
writeWAV("voice_wyvern_sad.wav", mixNotes(0.36, [
  { start: 0.00, dur: 0.32, f0: 460, f1: 270, wave: warmSaw, vibHz: 12, vibAmp: 14, vol: 0.45, r: 0.14 },
]));
writeWAV("voice_wyvern_grumpy.wav", mixNotes(0.26, [
  { start: 0.00, dur: 0.22, f0: 260, f1: 195, wave: warmSaw, vibHz: 22, vibAmp: 16, vol: 0.52, r: 0.09 },
]));

// Moonkin Hatchling: cozy soft two-note owl "hoo-hoot!"
writeWAV("voice_moonkin_happy.wav", mixNotes(0.38, [
  { start: 0.00, dur: 0.13, f0: 466, f1: 523, wave: sine, vol: 0.55, a: 0.015, r: 0.05 },
  { start: 0.16, dur: 0.20, f0: 587, f1: 698, wave: sine, vol: 0.60, a: 0.015, r: 0.10 },
]));
writeWAV("voice_moonkin_sad.wav", mixNotes(0.40, [
  { start: 0.00, dur: 0.16, f0: 523, f1: 466, wave: sine, vol: 0.50, a: 0.02, r: 0.07 },
  { start: 0.18, dur: 0.20, f0: 440, f1: 370, wave: sine, vol: 0.48, a: 0.02, r: 0.10 },
]));
writeWAV("voice_moonkin_grumpy.wav", mixNotes(0.26, [
  { start: 0.00, dur: 0.11, f0: 330, f1: 294, wave: tri, vol: 0.50, r: 0.04 },
  { start: 0.12, dur: 0.12, f0: 294, f1: 247, wave: tri, vol: 0.52, r: 0.05 },
]));

// Whelpling: tiny dragon chirp + soft ember puff
writeWAV("voice_whelpling_happy.wav", mixNotes(0.32, [
  { start: 0.00, dur: 0.14, f0: 620, f1: 1080, wave: softSquare, vol: 0.45, noise: 0.12, r: 0.06 },
  { start: 0.14, dur: 0.16, f0: 780, f1: 1220, wave: tri, vol: 0.50, noise: 0.16, r: 0.08 },
]));
writeWAV("voice_whelpling_sad.wav", mixNotes(0.34, [
  { start: 0.00, dur: 0.30, f0: 740, f1: 380, wave: tri, vibHz: 15, vibAmp: 22, vol: 0.46, noise: 0.06, r: 0.12 },
]));
writeWAV("voice_whelpling_grumpy.wav", mixNotes(0.28, [
  { start: 0.00, dur: 0.24, f0: 360, f1: 240, wave: softSquare, vol: 0.42, noise: 0.22, r: 0.09 },
]));

// Murloc: iconic playful bubbly FM-modulated "mrglrgl!" warble!
function buildMurlocWarble(dur, baseF, endF, warbleHz, warbleDepth) {
  let phase = 0;
  return synth(dur, (t) => {
    const frac = t / dur;
    const f = baseF + (endF - baseF) * frac + Math.sin(TWO_PI * warbleHz * t) * warbleDepth;
    phase += f / SAMPLE_RATE;
    const e = envADSR(t, dur, 0.015, 0.05, 0.72, 0.08);
    return (0.65 * tri(phase) + 0.35 * sine(phase * 1.5)) * e;
  });
}

writeWAV("voice_murloc_happy.wav", buildMurlocWarble(0.34, 460, 760, 24, 150));
writeWAV("voice_murloc_sad.wav", buildMurlocWarble(0.36, 560, 290, 16, 85));
writeWAV("voice_murloc_grumpy.wav", buildMurlocWarble(0.28, 340, 230, 20, 75));

console.log("Done generating 24 Azerotchi sound clips.");
