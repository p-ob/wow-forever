#!/usr/bin/env node
/**
 * ElevenLabs Sound Effects generator for Azerotchi (World of Warcraft: Forever).
 *
 * Reads prompt definitions from addons/Azerotchi/art/sound_prompts.json and calls
 * POST https://api.elevenlabs.io/v1/sound-generation to produce compact .mp3 clips
 * under addons/Azerotchi/src/Sounds/.
 *
 * Setup:
 *   Add ELEVENLABS_API_KEY=sk_... to a gitignored .env file at the repo root
 *   (or set ELEVENLABS_API_KEY in your shell environment).
 *
 * Usage:
 *   node addons/Azerotchi/art/generate_elevenlabs_sounds.mjs --list
 *   node addons/Azerotchi/art/generate_elevenlabs_sounds.mjs --only voice_wyvern_sick,voice_wyvern_drink
 *   node addons/Azerotchi/art/generate_elevenlabs_sounds.mjs --skip-existing
 *   node addons/Azerotchi/art/generate_elevenlabs_sounds.mjs
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { adjustMp3GainDb } from "./mp3_gain.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..", "..", "..");
const SOUND_DIR = path.resolve(__dirname, "..", "src", "Sounds");
const SPECIES_DIR = path.resolve(__dirname, "..", "src", "Species");
const PROMPTS_PATH = path.join(__dirname, "sound_prompts.json");
fs.mkdirSync(SOUND_DIR, { recursive: true });

function resolveClipPath(clipId) {
  const m = /^voice_([a-z0-9_]+)_([a-z0-9]+)$/.exec(clipId);
  if (m) {
    const dir = path.join(SPECIES_DIR, m[1]);
    fs.mkdirSync(dir, { recursive: true });
    return path.join(dir, `voice_${m[2]}.mp3`);
  }
  return path.join(SOUND_DIR, `${clipId}.mp3`);
}

const manifest = JSON.parse(fs.readFileSync(PROMPTS_PATH, "utf8"));
const OUTPUT_FORMAT = manifest.outputFormat || "mp3_44100_128";
const DEFAULT_GAIN_DB = typeof manifest.gainDb === "number" ? manifest.gainDb : -12;
const CLIPS = manifest.clips || [];
const API_URL = `https://api.elevenlabs.io/v1/sound-generation?output_format=${OUTPUT_FORMAT}`;

function loadApiKey() {
  if (process.env.ELEVENLABS_API_KEY) {
    return process.env.ELEVENLABS_API_KEY.trim();
  }
  const envPath = path.join(REPO_ROOT, ".env");
  if (fs.existsSync(envPath)) {
    const lines = fs.readFileSync(envPath, "utf8").split(/\r?\n/);
    for (const raw of lines) {
      const line = raw.trim();
      if (!line || line.startsWith("#")) continue;
      const eq = line.indexOf("=");
      if (eq === -1) continue;
      const k = line.slice(0, eq).trim();
      let v = line.slice(eq + 1).trim();
      if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
        v = v.slice(1, -1);
      }
      if (k === "ELEVENLABS_API_KEY" && v) {
        return v;
      }
    }
  }
  return "";
}

async function generateClip(apiKey, clip) {
  const res = await fetch(API_URL, {
    method: "POST",
    headers: {
      "xi-api-key": apiKey,
      "Content-Type": "application/json",
      Accept: "audio/mpeg",
    },
    body: JSON.stringify({
      text: clip.prompt,
      duration_seconds: clip.duration,
      prompt_influence: clip.influence,
    }),
  });

  if (!res.ok) {
    const errText = await res.text().catch(() => "");
    throw new Error(`ElevenLabs API ${res.status} for '${clip.id}': ${errText}`);
  }

  const buf = Buffer.from(await res.arrayBuffer());
  const gainDb = typeof clip.gainDb === "number" ? clip.gainDb : DEFAULT_GAIN_DB;
  if (gainDb !== 0) {
    adjustMp3GainDb(buf, gainDb);
  }
  const outPath = resolveClipPath(clip.id);
  fs.writeFileSync(outPath, buf);
  console.log(`  Wrote ${path.relative(process.cwd(), outPath)} (${(buf.length / 1024).toFixed(1)} KB, gain ${gainDb} dB)`);
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes("--list")) {
    for (const c of CLIPS) {
      console.log(`${c.id.padEnd(24)} (${c.duration.toFixed(1)}s)  ${c.prompt}`);
    }
    return;
  }

  let onlySet = null;
  const onlyIdx = args.indexOf("--only");
  if (onlyIdx !== -1 && args[onlyIdx + 1]) {
    onlySet = new Set(args[onlyIdx + 1].split(",").map((s) => s.trim()).filter(Boolean));
  }
  const skipExisting = args.includes("--skip-existing");

  const targets = CLIPS.filter((c) => !onlySet || onlySet.has(c.id));
  if (targets.length === 0) {
    console.error("No matching clip IDs found. Use --list to see valid IDs.");
    process.exit(1);
  }

  const apiKey = loadApiKey();
  if (!apiKey) {
    console.error("Missing ELEVENLABS_API_KEY. Set it in your environment or in a gitignored .env file at the repo root:");
    console.error("  ELEVENLABS_API_KEY=sk_...");
    process.exit(1);
  }

  console.log(`Generating ${targets.length} Azerotchi sound clip(s) via ElevenLabs (${OUTPUT_FORMAT})...`);
  for (const clip of targets) {
    const outPath = resolveClipPath(clip.id);
    if (skipExisting && fs.existsSync(outPath)) {
      console.log(`  Skipped ${path.relative(process.cwd(), outPath)} (already exists)`);
      continue;
    }
    await generateClip(apiKey, clip);
  }
  console.log("Done.");
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
