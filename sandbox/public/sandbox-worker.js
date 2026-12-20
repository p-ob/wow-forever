// Custom @wowlua/web Web Worker for the WoW: Forever local sandbox.
// Adds binary asset loading (.tga/.png/.blp), pause/speed/frame-step clock control,
// and live outbound addon-message polling on top of @wowlua/web's Playground.

import { load, version, createScreen, Playground } from "/wowlua/index.js";
import { Installation } from "/wowlua/installation.js";

const post = (output) => postMessage({ output });

let playground = null;
let ready = null;
let screen = null;
let loopRunning = false;
let paused = false;
let speed = 1.0;
let virtualNow = performance.now();
let lastRealNow = performance.now();

function start(wasmUrl = "/wowlua/pkg/wowlua_web_bg.wasm") {
    ready ??= load(wasmUrl).then(() => {
        playground = new Playground();
        startLoop();
    });
    return ready;
}

function advanceVirtual(dtMs) {
    if (!playground || !playground.running) return [];
    virtualNow += dtMs;
    playground.raw.setTime(Date.now(), virtualNow);
    const outputs = JSON.parse(playground.raw.advance(virtualNow));
    for (const o of outputs) post(o);
    screen?.draw(playground.raw);
    return outputs;
}

function startLoop() {
    if (loopRunning) return;
    loopRunning = true;
    const raf = typeof requestAnimationFrame === "function"
        ? requestAnimationFrame
        : (fn) => setTimeout(fn, 1000 / 60);

    const tick = () => {
        if (!loopRunning) return;
        const realNow = performance.now();
        const rawDt = Math.min(realNow - lastRealNow, 100);
        lastRealNow = realNow;

        if (playground && playground.running) {
            if (!paused && speed > 0) {
                try {
                    advanceVirtual(rawDt * speed);
                } catch (err) {
                    post({ kind: "error", text: String(err?.message ?? err) });
                }
            } else if (screen) {
                try {
                    screen.draw(playground.raw);
                } catch {}
            }
        }
        raf(tick);
    };
    raf(tick);
}

function base64ToBytes(b64) {
    const bin = atob(b64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) {
        bytes[i] = bin.charCodeAt(i);
    }
    return bytes;
}

onmessage = async (event) => {
    const m = event.data;
    try {
        if (m.wasm !== undefined) {
            await start(m.wasm);
            return;
        }
        await start();

        if (m.resize !== undefined) {
            screen?.resize(m.resize[0], m.resize[1]);
            return;
        }

        let result;
        if (m.canvas !== undefined) {
            screen = await createScreen(m.canvas);
            result = screen.backend;
        } else if (m.call === "version") {
            result = version();
        } else if (m.call === "loadBundle") {
            const bundle = m.args?.[0];
            if (playground.running) playground.stop();
            playground.reset(bundle.files || {});
            // Load binary assets (.tga/.png/.blp) into the virtual filesystem
            const bins = bundle.binaryFiles || {};
            for (const [relPath, b64] of Object.entries(bins)) {
                const bytes = base64ToBytes(b64);
                playground.raw.writeHostFile(`/playground/${relPath}`, bytes);
            }
            result = {
                textFiles: Object.keys(bundle.files || {}).length,
                binaryFiles: Object.keys(bins).length,
            };
        } else if (m.call === "run") {
            virtualNow = performance.now();
            lastRealNow = virtualNow;
            playground.raw.setTime(Date.now(), virtualNow);
            result = playground.run(m.args?.[0] ?? { flavor: "camelot", blizzardUI: false });
            if (result.ok && screen) {
                screen.draw(playground.raw);
            }
        } else if (m.call === "stop") {
            playground.stop();
            result = true;
        } else if (m.call === "setPaused") {
            paused = Boolean(m.args?.[0]);
            lastRealNow = performance.now();
            result = { paused };
        } else if (m.call === "setSpeed") {
            speed = Math.max(0.05, Math.min(16, Number(m.args?.[0]) || 1));
            result = { speed };
        } else if (m.call === "stepFrame") {
            const ms = Number(m.args?.[0]) || (1000 / 60);
            result = advanceVirtual(ms);
        } else if (m.call === "input") {
            result = playground.input(m.args?.[0]);
            for (const o of result) post(o);
            if (screen && playground.running) screen.draw(playground.raw);
        } else if (m.call === "world") {
            result = playground.world(m.args?.[0] ?? "");
            for (const o of result) post(o);
            if (screen && playground.running) screen.draw(playground.raw);
        } else if (m.call === "screenSize") {
            result = playground.screenSize();
        } else if (m.call === "snapshot") {
            if (!screen) throw new Error("No canvas attached");
            const png = await screen.snapshot(playground.raw, m.args?.[0] ?? 1);
            result = new Blob([png], { type: "image/png" });
        } else if (m.call === "loadBlizzardUI") {
            const opts = {
                flavor: "camelot",
                ...(m.args?.[0] ?? {}),
                onProgress: (done, total) => postMessage({ progress: [done, total] }),
            };
            const loaded = await playground.loadBlizzardUI(opts);
            result = { flavor: loaded.flavor, commit: loaded.commit };
        } else if (m.call === "useInstallation") {
            const [source, { flavor = "camelot" } = {}] = m.args ?? [];
            const install = typeof source?.entries === "function" && source.kind === "directory"
                ? await Installation.fromHandle(source)
                : Installation.fromFiles(source);
            install.expose();
            result = { ...JSON.parse(playground.raw.useInstallation(flavor)), files: install.files.size };
        } else {
            throw new Error(`Unknown worker method: ${m.call}`);
        }
        postMessage({ id: m.id, result });
    } catch (error) {
        if (m.id !== undefined) {
            postMessage({ id: m.id, error: String(error?.message ?? error) });
        } else {
            post({ kind: "error", text: String(error?.message ?? error) });
        }
    }
};
