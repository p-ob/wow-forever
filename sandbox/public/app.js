import { SandboxClient, luaQuote } from "/sandbox-client.js";

const QUICK_COMMANDS = {
    Azerotchi: [
        "/tchi status",
        "/tchi adopt gryphon Pip",
        "/tchi adopt murloc Murky",
        "/tchi feed",
        "/tchi pet",
        "/tchi nap",
        "/tchi list",
    ],
    Squawker: ["/squawk", "/squawk settings", "/squawk help"],
    Dowser: ["/dw", "/dw help"],
    Annalist: ["/annal", "/annal help"],
    Commander: ["/cmd", "/cmd help"],
    Banker: ["/banker", "/banker help"],
};

const LUA_SNIPPETS = {
    dumpAzerotchi: `if AzerotchiDB then
    print("Active shared:", AzerotchiDB.sharedMode, "Pets:", AzerotchiDB.pets and "table" or "nil")
    for id, pet in pairs(AzerotchiDB.pets or {}) do
        print(id, pet.name, pet.species, pet.stage, "hunger=" .. tostring(pet.hunger), "mood=" .. tostring(pet.mood))
    end
else
    print("AzerotchiDB is nil")
end`,
    listFrames: `local count = 0
for k, v in pairs(_G) do
    if type(v) == "table" and type(v.IsShown) == "function" then
        local ok, shown = pcall(v.IsShown, v)
        if ok and shown then
            count = count + 1
            if count <= 25 then print("Frame:", k, v:GetObjectType()) end
        end
    end
end
print("Total shown global frames:", count)`,
    spawnHogger: `local hogger = mock.spawnUnit({ name = "Hogger", level = 11, reaction = "hostile", health = 420, maxHealth = 420 })
mock.player:target(hogger)
print("Spawned and targeted Hogger")`,
    playerInfo: `print("Player:", UnitName("player"), "Level:", UnitLevel("player"), "Zone:", GetRealZoneText(), "Time:", string.format("%.1fs", GetTime()))`,
    sentAddon: `local msgs = mock.sentAddonMessages()
print("Outbound addon messages:", #msgs)
for i, m in ipairs(msgs) do
    print(i, m.chatType, m.prefix, m.target or "-", m.message)
end`,
};

// DOM references
const statusDot = document.getElementById("statusDot");
const statusText = document.getElementById("statusText");
const addonSelect = document.getElementById("addonSelect");
const reloadBtn = document.getElementById("reloadBtn");
const autoReloadToggle = document.getElementById("autoReloadToggle");
const twoPlayerBtn = document.getElementById("twoPlayerBtn");
const blizzardUiBtn = document.getElementById("blizzardUiBtn");
const wowFolderBtn = document.getElementById("wowFolderBtn");
const screenshotBtn = document.getElementById("screenshotBtn");

const canvasGrid = document.getElementById("canvasGrid");
const stageA = document.getElementById("stageA");
const stageB = document.getElementById("stageB");
const canvasA = document.getElementById("gameCanvasA");
const canvasB = document.getElementById("gameCanvasB");
const canvasOverlayA = document.getElementById("canvasOverlayA");
const canvasOverlayB = document.getElementById("canvasOverlayB");
const overlayMessageA = document.getElementById("overlayMessageA");
const overlayMessageB = document.getElementById("overlayMessageB");

const targetSelect = document.getElementById("targetSelect");
const slashForm = document.getElementById("slashForm");
const slashInput = document.getElementById("slashInput");
const quickChips = document.getElementById("quickChips");
const logFeed = document.getElementById("logFeed");
const clearLogBtn = document.getElementById("clearLogBtn");
const pauseBtn = document.getElementById("pauseBtn");
const stepFrameBtn = document.getElementById("stepFrameBtn");
const speedSelect = document.getElementById("speedSelect");
const customEventForm = document.getElementById("customEventForm");
const eventNameInput = document.getElementById("eventNameInput");
const eventArgsInput = document.getElementById("eventArgsInput");
const peerChatForm = document.getElementById("peerChatForm");
const peerSenderInput = document.getElementById("peerSenderInput");
const peerChannelSelect = document.getElementById("peerChannelSelect");
const peerMessageInput = document.getElementById("peerMessageInput");
const addonMsgForm = document.getElementById("addonMsgForm");
const addonPrefixInput = document.getElementById("addonPrefixInput");
const addonChannelSelect = document.getElementById("addonChannelSelect");
const addonSenderInput = document.getElementById("addonSenderInput");
const addonPayloadInput = document.getElementById("addonPayloadInput");
const refreshOutboundBtn = document.getElementById("refreshOutboundBtn");
const outboundList = document.getElementById("outboundList");
const luaInput = document.getElementById("luaInput");
const runLuaBtn = document.getElementById("runLuaBtn");
const clearLuaBtn = document.getElementById("clearLuaBtn");

const PLAYERS = {
    A: {
        name: "Hero",
        realm: "Camelot",
        fullName: "Hero-Camelot",
        guid: "Player-16001-00000001",
        class: "PALADIN",
        level: 20,
    },
    B: {
        name: "Elara",
        realm: "Camelot",
        fullName: "Elara-Camelot",
        guid: "Player-16001-00000002",
        class: "PRIEST",
        level: 20,
    },
};

function makePlayerProfile(player) {
    return JSON.stringify({
        character: {
            name: player.name,
            realm: player.realm,
            guid: player.guid,
            class: player.class,
            level: player.level,
        },
    });
}

function matchesWhisperTarget(target, receiver) {
    const t = String(target || "").trim().toLowerCase();
    if (!t) return false;
    return t === receiver.name.toLowerCase() || t === receiver.fullName.toLowerCase();
}

const clientA = new SandboxClient("Player A", PLAYERS.A.name);
let clientB = null;
let clientBAttached = false;
let twoPlayerMode = false;
let bridgeTimer = null;
let bridgeBusy = false;

let backendName = "";
let blizzardUiLoaded = false;
let currentAddon = "";
let lastBundle = null;
let paused = false;
let currentSpeed = 1;
let logFilter = "all";
let watchSource = null;
const logEntries = [];

function activeClients() {
    if (!twoPlayerMode || !clientB) return [clientA];
    const target = targetSelect.value;
    if (target === "B") return [clientB];
    if (target === "BOTH") return [clientA, clientB];
    return [clientA];
}

function primaryClient() {
    return twoPlayerMode && clientB && targetSelect.value === "B" ? clientB : clientA;
}

function allClients() {
    return twoPlayerMode && clientB ? [clientA, clientB] : [clientA];
}

function setStatus(text, state = "idle") {
    statusText.textContent = text;
    statusDot.classList.remove("running", "error");
    if (state === "running") statusDot.classList.add("running");
    if (state === "error") statusDot.classList.add("error");
}

function showOverlay(msg, which = "A") {
    if (which === "A" || which === "BOTH") {
        overlayMessageA.textContent = msg;
        canvasOverlayA.classList.remove("hidden");
    }
    if ((which === "B" || which === "BOTH") && twoPlayerMode) {
        overlayMessageB.textContent = msg;
        canvasOverlayB.classList.remove("hidden");
    }
}

function hideOverlay(which = "BOTH") {
    if (which === "A" || which === "BOTH") canvasOverlayA.classList.add("hidden");
    if (which === "B" || which === "BOTH") canvasOverlayB.classList.add("hidden");
}

function updateTargetHighlight() {
    const t = targetSelect.value;
    stageA.classList.toggle("active-target", t === "A" || t === "BOTH");
    stageB.classList.toggle("active-target", t === "B" || t === "BOTH");
}

function formatWowColors(text) {
    const frag = document.createDocumentFragment();
    const regex = /\|c[0-9a-fA-F]{2}([0-9a-fA-F]{6})([\s\S]*?)(?:\|r|$)/g;
    let lastIndex = 0;
    let match;
    while ((match = regex.exec(text)) !== null) {
        if (match.index > lastIndex) {
            frag.appendChild(document.createTextNode(text.slice(lastIndex, match.index)));
        }
        const span = document.createElement("span");
        span.style.color = `#${match[1]}`;
        span.textContent = match[2];
        frag.appendChild(span);
        lastIndex = regex.lastIndex;
    }
    if (lastIndex < text.length) {
        frag.appendChild(document.createTextNode(text.slice(lastIndex)));
    }
    return frag;
}

function appendLog(kind, text, stack = "", tag = "") {
    let category = kind;
    let display = String(text ?? "");
    if (kind === "print" && display.startsWith("[CHAT] ")) {
        category = "chat";
        display = display.slice("[CHAT] ".length);
    }
    if (tag) {
        display = `[${tag}] ${display}`;
    }
    const entry = {
        time: new Date().toLocaleTimeString([], { hour12: false }),
        category,
        text: display,
        stack,
        el: null,
    };
    logEntries.push(entry);
    if (logEntries.length > 500) {
        const evicted = logEntries.shift();
        if (evicted?.el && evicted.el.parentNode) {
            evicted.el.remove();
            evicted.el = null;
        }
    }
    if (matchesFilter(entry)) {
        renderLogEntry(entry);
    }
}

function matchesFilter(entry) {
    if (logFilter === "all") return true;
    return entry.category === logFilter;
}

function renderLogEntry(entry) {
    const el = document.createElement("div");
    el.className = `log-entry ${entry.category}`;
    const ts = document.createElement("span");
    ts.className = "ts";
    ts.textContent = `[${entry.time}]`;
    el.appendChild(ts);
    el.appendChild(formatWowColors(entry.text));
    if (entry.stack) {
        const st = document.createElement("div");
        st.className = "log-stack";
        st.textContent = entry.stack;
        el.appendChild(st);
    }
    entry.el = el;
    logFeed.appendChild(el);
    logFeed.scrollTop = logFeed.scrollHeight;
}

function rerenderLog() {
    logFeed.innerHTML = "";
    for (const entry of logEntries) {
        entry.el = null;
        if (matchesFilter(entry)) renderLogEntry(entry);
    }
}

function renderQuickChips(addonName) {
    quickChips.innerHTML = "";
    const cmds = QUICK_COMMANDS[addonName] || [];
    for (const cmd of cmds) {
        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = "chip-btn";
        btn.textContent = cmd;
        btn.addEventListener("click", () => runSlash(cmd));
        quickChips.appendChild(btn);
    }
}

function wireClientListeners(c, shortTag) {
    c.onOutput((o) => {
        if (o.text && (o.text.startsWith("__OUTBOUND_JSON__") || o.text.startsWith("__DRAIN_ADDON__"))) return;
        const tag = twoPlayerMode ? shortTag : "";
        appendLog(o.kind || "print", o.text, o.stack || "", tag);
    });
    c.onProgress((done, total) => {
        const pct = total > 0 ? Math.round((done / total) * 100) : 0;
        showOverlay(`Loading Blizzard Camelot UI (${shortTag})… ${done}/${total} (${pct}%)`, shortTag);
    });
}

wireClientListeners(clientA, "A");

async function ensureClientB() {
    if (clientB) return clientB;
    clientB = new SandboxClient("Player B", "Elara");
    wireClientListeners(clientB, "B");
    if (!clientBAttached) {
        await clientB.attachCanvas(canvasB);
        clientBAttached = true;
    }
    if (blizzardUiLoaded) {
        await clientB.loadBlizzardUI({ flavor: "camelot" });
    }
    return clientB;
}

async function linkABParty() {
    if (!twoPlayerMode || !clientB) {
        appendLog("system", "Enable 2-Player Split mode to link Player A and Player B in a party.");
        return;
    }
    const pA = PLAYERS.A;
    const pB = PLAYERS.B;
    await Promise.all([
        clientA.world(`
            mock.leaveGroup()
            mock.addToGroup(mock.spawnUnit({
                name = ${luaQuote(pB.name)},
                realm = ${luaQuote(pB.realm)},
                guid = ${luaQuote(pB.guid)},
                class = ${luaQuote(pB.class)},
                level = ${pB.level},
                reaction = "friendly",
            }))
        `),
        clientB.world(`
            mock.leaveGroup()
            mock.addToGroup(mock.spawnUnit({
                name = ${luaQuote(pA.name)},
                realm = ${luaQuote(pA.realm)},
                guid = ${luaQuote(pA.guid)},
                class = ${luaQuote(pA.class)},
                level = ${pA.level},
                reaction = "friendly",
            }))
        `),
    ]);
    appendLog("system", `Linked Player A (${pA.fullName}) and Player B (${pB.fullName}) into a 2-player party.`);
}

function startBridgeLoop() {
    stopBridgeLoop();
    bridgeTimer = setInterval(async () => {
        if (!twoPlayerMode || !clientB || bridgeBusy) return;
        bridgeBusy = true;
        try {
            const [fromA, fromB] = await Promise.all([
                clientA.drainSentAddonMessages(),
                clientB.drainSentAddonMessages(),
            ]);
            let forwarded = false;
            for (const m of fromA) {
                const channel = m.chatType || "PARTY";
                if (channel.toUpperCase() === "WHISPER" && !matchesWhisperTarget(m.target, PLAYERS.B)) {
                    continue;
                }
                await clientB.receiveAddonMessage(m.prefix, m.message, channel, PLAYERS.A.fullName);
                appendLog("system", `Bridge A → B [${channel}] ${m.prefix}: ${m.message}`);
                forwarded = true;
            }
            for (const m of fromB) {
                const channel = m.chatType || "PARTY";
                if (channel.toUpperCase() === "WHISPER" && !matchesWhisperTarget(m.target, PLAYERS.A)) {
                    continue;
                }
                await clientA.receiveAddonMessage(m.prefix, m.message, channel, PLAYERS.B.fullName);
                appendLog("system", `Bridge B → A [${channel}] ${m.prefix}: ${m.message}`);
                forwarded = true;
            }
            if (forwarded) {
                await refreshOutboundMessages();
            }
        } catch {
            // Ignore transient bridge errors during reload
        } finally {
            bridgeBusy = false;
        }
    }, 220);
}

function stopBridgeLoop() {
    if (bridgeTimer) {
        clearInterval(bridgeTimer);
        bridgeTimer = null;
    }
}

async function bootClient(c, bundle, playerConfig) {
    const loaded = await c.loadBundle(bundle);
    const started = await c.run({
        flavor: "camelot",
        blizzardUI: blizzardUiLoaded,
        profileText: makePlayerProfile(playerConfig),
    });
    if (started.ok) {
        await c.setPaused(paused);
        await c.setSpeed(currentSpeed);
    }
    return { loaded, started };
}

async function runSlash(cmd) {
    if (!cmd.trim()) return;
    const targets = activeClients();
    const tag = twoPlayerMode ? (targets.length === 2 ? "A+B" : targets[0].label === "Player A" ? "A" : "B") : "";
    appendLog("system", `> ${cmd.trim()}`, "", tag);
    for (const c of targets) {
        try {
            await c.slash(cmd);
        } catch (err) {
            appendLog("error", `Slash failed: ${err.message}`, "", twoPlayerMode ? c.label : "");
        }
    }
}

function connectWatch(addonName) {
    if (watchSource) {
        watchSource.close();
        watchSource = null;
    }
    if (!addonName) return;
    watchSource = new EventSource(`/api/addon/${encodeURIComponent(addonName)}/watch`);
    watchSource.onmessage = (event) => {
        try {
            const payload = JSON.parse(event.data);
            if (payload.event === "changed" && autoReloadToggle.checked) {
                appendLog("system", `File changed (${payload.file || addonName}) — reloading…`);
                loadAndRunAddon(addonName);
            }
        } catch {}
    };
}

async function loadAndRunAddon(addonName) {
    if (!addonName) return;
    currentAddon = addonName;
    renderQuickChips(addonName);
    showOverlay(`Loading ${addonName} from disk…`, "BOTH");
    setStatus(`Loading ${addonName}…`, "idle");

    try {
        const res = await fetch(`/api/addon/${encodeURIComponent(addonName)}`);
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const bundle = await res.json();
        lastBundle = bundle;

        const jobs = [bootClient(clientA, bundle, PLAYERS.A)];
        if (twoPlayerMode) {
            await ensureClientB();
            jobs.push(bootClient(clientB, bundle, PLAYERS.B));
        }
        const results = await Promise.all(jobs);

        for (const r of results) {
            if (!r.started.ok) {
                const diagText = (r.started.diagnostics || []).map((d) => d.text || d.message).join("\n");
                const msg = r.started.error || diagText || "Failed to start addon";
                appendLog("error", `Failed to start ${addonName}:\n${msg}`);
                setStatus(`Error starting ${addonName}`, "error");
                hideOverlay("BOTH");
                return;
            }
        }

        if (paused) {
            paused = false;
            pauseBtn.textContent = "Pause";
            await Promise.all(allClients().map((c) => c.setPaused(false)));
        }

        if (twoPlayerMode && clientB) {
            await linkABParty();
            startBridgeLoop();
        }

        const url = new URL(window.location.href);
        url.searchParams.set("addon", addonName);
        window.history.replaceState({}, "", url);

        const loaded = results[0].loaded;
        appendLog(
            "system",
            `Loaded ${bundle.title} v${bundle.version} (${loaded.textFiles} source files, ${loaded.binaryFiles} binary assets) on camelot${twoPlayerMode ? " [2-Player Split]" : ""}.`,
        );
        setStatus(
            `Running ${bundle.name} • ${backendName || "canvas"}${twoPlayerMode ? " • 2-Player" : ""}${blizzardUiLoaded ? " • Blizzard UI" : ""}`,
            "running",
        );
        hideOverlay("BOTH");
        connectWatch(addonName);
        await refreshOutboundMessages();
    } catch (err) {
        appendLog("error", `Load error: ${err.message}`);
        setStatus("Load failed", "error");
        hideOverlay("BOTH");
    }
}

async function refreshOutboundMessages() {
    try {
        const c = primaryClient();
        const out = await c.world(`
            local msgs = mock.sentAddonMessages()
            local lines = {}
            for i = 1, #msgs do
                local m = msgs[i]
                lines[#lines + 1] = table.concat({
                    tostring(m.chatType or ""),
                    tostring(m.prefix or ""),
                    tostring(m.target or ""),
                    tostring(m.message or "")
                }, "\\t")
            end
            print("__OUTBOUND_JSON__" .. table.concat(lines, "\\n"))
        `);
        const marker = (out || []).find((o) => o.text && o.text.startsWith("__OUTBOUND_JSON__"));
        const raw = marker ? marker.text.slice("__OUTBOUND_JSON__".length) : "";
        const rows = raw ? raw.split("\n").filter(Boolean) : [];
        outboundList.innerHTML = "";
        if (rows.length === 0) {
            outboundList.innerHTML = '<div class="empty-state">No outbound addon messages yet.</div>';
            return;
        }
        rows.reverse().forEach((line) => {
            const [chatType, prefix, target, ...rest] = line.split("\t");
            const message = rest.join("\t");
            const item = document.createElement("div");
            item.className = "outbound-item";
            const meta = document.createElement("div");
            meta.className = "outbound-meta";
            const metaLabel = document.createElement("span");
            metaLabel.textContent = `[${chatType}] ${prefix}${target ? ` → ${target}` : ""}`;
            meta.appendChild(metaLabel);
            const echoBtn = document.createElement("button");
            echoBtn.className = "btn btn-sm";
            echoBtn.textContent = "Echo as Peer";
            echoBtn.addEventListener("click", async () => {
                const sender = addonSenderInput.value.trim() || "Elara-Camelot";
                await c.receiveAddonMessage(prefix, message, chatType || "PARTY", sender);
                appendLog("system", `Echoed [${chatType}] ${prefix} from ${sender}: ${message}`);
            });
            meta.appendChild(echoBtn);
            const body = document.createElement("div");
            body.textContent = message;
            item.appendChild(meta);
            item.appendChild(body);
            outboundList.appendChild(item);
        });
    } catch {
        // Ignore if not yet running
    }
}

// 2-Player Split Toggle
twoPlayerBtn.addEventListener("click", async () => {
    twoPlayerMode = !twoPlayerMode;
    twoPlayerBtn.classList.toggle("btn-active", twoPlayerMode);
    twoPlayerBtn.textContent = twoPlayerMode ? "2-Player Split: ON" : "2-Player Split";
    canvasGrid.classList.toggle("split", twoPlayerMode);
    stageB.classList.toggle("hidden", !twoPlayerMode);
    targetSelect.classList.toggle("hidden", !twoPlayerMode);
    updateTargetHighlight();

    if (twoPlayerMode) {
        showOverlay("Starting Player B (Elara-Camelot)…", "B");
        try {
            await ensureClientB();
            if (lastBundle) {
                const res = await bootClient(clientB, lastBundle, PLAYERS.B);
                if (!res.started.ok) {
                    appendLog("error", `Player B start error: ${res.started.error || "unknown"}`);
                }
            }
            await linkABParty();
            startBridgeLoop();
            setStatus(
                `Running ${currentAddon} • ${backendName || "canvas"} • 2-Player${blizzardUiLoaded ? " • Blizzard UI" : ""}`,
                "running",
            );
        } catch (err) {
            appendLog("error", `Failed to start Player B: ${err.message}`);
        } finally {
            hideOverlay("B");
        }
    } else {
        stopBridgeLoop();
        targetSelect.value = "A";
        updateTargetHighlight();
        if (clientB) {
            await clientB.stop().catch(() => {});
        }
        setStatus(
            `Running ${currentAddon} • ${backendName || "canvas"}${blizzardUiLoaded ? " • Blizzard UI" : ""}`,
            "running",
        );
        appendLog("system", "Returned to 1-Player mode.");
    }
});

stageA.addEventListener("mousedown", () => {
    if (!twoPlayerMode) return;
    targetSelect.value = "A";
    updateTargetHighlight();
});

stageB.addEventListener("mousedown", () => {
    if (!twoPlayerMode) return;
    targetSelect.value = "B";
    updateTargetHighlight();
});

targetSelect.addEventListener("change", updateTargetHighlight);

// UI Event Listeners
addonSelect.addEventListener("change", () => loadAndRunAddon(addonSelect.value));
reloadBtn.addEventListener("click", () => loadAndRunAddon(addonSelect.value));

slashForm.addEventListener("submit", (e) => {
    e.preventDefault();
    const cmd = slashInput.value;
    slashInput.value = "";
    runSlash(cmd);
});

clearLogBtn.addEventListener("click", () => {
    logEntries.length = 0;
    logFeed.innerHTML = "";
});

document.querySelectorAll("[data-log-filter]").forEach((btn) => {
    btn.addEventListener("click", () => {
        document.querySelectorAll("[data-log-filter]").forEach((b) => b.classList.remove("active"));
        btn.classList.add("active");
        logFilter = btn.dataset.logFilter;
        rerenderLog();
    });
});

document.querySelectorAll(".tab-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
        const tab = btn.dataset.tab;
        document.querySelectorAll(".tab-btn").forEach((b) => b.classList.toggle("active", b === btn));
        document.querySelectorAll(".tab-pane").forEach((p) => p.classList.toggle("active", p.dataset.pane === tab));
    });
});

pauseBtn.addEventListener("click", async () => {
    paused = !paused;
    await Promise.all(allClients().map((c) => c.setPaused(paused)));
    pauseBtn.textContent = paused ? "Resume" : "Pause";
    appendLog("system", paused ? "Clock paused." : "Clock resumed.");
});

stepFrameBtn.addEventListener("click", async () => {
    if (!paused) {
        paused = true;
        await Promise.all(allClients().map((c) => c.setPaused(true)));
        pauseBtn.textContent = "Resume";
    }
    await Promise.all(activeClients().map((c) => c.stepFrame(1000 / 60)));
});

speedSelect.addEventListener("change", async () => {
    const sp = Number(speedSelect.value) || 1;
    currentSpeed = sp;
    await Promise.all(allClients().map((c) => c.setSpeed(sp)));
    appendLog("system", `Clock speed set to ${sp}x.`);
});

document.querySelectorAll("[data-skip]").forEach((btn) => {
    btn.addEventListener("click", async () => {
        const sec = Number(btn.dataset.skip);
        try {
            await Promise.all(activeClients().map((c) => c.skipSeconds(sec)));
            appendLog("system", `Fast-forwarded virtual clock by ${btn.textContent}.`);
        } catch (err) {
            appendLog("error", `Time skip failed: ${err.message}`);
        }
    });
});

const WORLD_ACTIONS = {
    enterCombat: `mock.player:enterCombat(); print("Entered combat")`,
    leaveCombat: `mock.player:leaveCombat(); print("Left combat")`,
    bossKill: `mock.startEncounter({ id = 1084, name = "Edwin VanCleef", difficultyID = 1, groupSize = 5 })
mock.endEncounter(true)
print("Simulated boss kill: Edwin VanCleef")`,
    levelUp: `local lvl = (UnitLevel("player") or 1) + 1
mock.setPlayer({ level = lvl })
mock.fireEvent("PLAYER_LEVEL_UP", lvl, 10, 10, 1, 1, 1, 1, 1, 1)
print("Simulated Level Up to " .. lvl)`,
    playerDeath: `mock.fireEvent("PLAYER_DEAD"); print("Fired PLAYER_DEAD")`,
    playerRes: `mock.fireEvent("PLAYER_ALIVE"); mock.fireEvent("PLAYER_UNGHOST"); print("Fired PLAYER_ALIVE / PLAYER_UNGHOST")`,
    restOn: `mock.setResting(true); print("Player is now resting (Inn)")`,
    restOff: `mock.setResting(false); print("Player left resting area")`,
    weatherClear: `mock.setWeather("clear", 0); print("Weather: clear")`,
    weatherRain: `mock.setWeather("rain", 0.8); print("Weather: rain")`,
    weatherSnow: `mock.setWeather("snow", 0.8); print("Weather: snow")`,
    timeDawn: `mock.setTimeOfDay(6, 0); print("Time of day: 06:00")`,
    timeNoon: `mock.setTimeOfDay(12, 0); print("Time of day: 12:00")`,
    timeNight: `mock.setTimeOfDay(23, 0); print("Time of day: 23:00")`,
};

document.querySelectorAll("[data-world-action]").forEach((btn) => {
    btn.addEventListener("click", async () => {
        const lua = WORLD_ACTIONS[btn.dataset.worldAction];
        if (!lua) return;
        try {
            await Promise.all(activeClients().map((c) => c.world(lua)));
        } catch (err) {
            appendLog("error", `World action failed: ${err.message}`);
        }
    });
});

customEventForm.addEventListener("submit", async (e) => {
    e.preventDefault();
    const ev = eventNameInput.value.trim();
    const args = eventArgsInput.value.trim();
    if (!ev) return;
    try {
        await Promise.all(activeClients().map((c) => c.fireEvent(ev, args)));
        appendLog("system", `Fired event ${ev}${args ? `(${args})` : ""}`);
    } catch (err) {
        appendLog("error", `fireEvent failed: ${err.message}`);
    }
});

peerChatForm.addEventListener("submit", async (e) => {
    e.preventDefault();
    const sender = peerSenderInput.value.trim() || "Elara-Camelot";
    const channel = peerChannelSelect.value;
    const msg = peerMessageInput.value.trim();
    if (!msg) return;
    const eventName = `CHAT_MSG_${channel}`;
    try {
        await Promise.all(
            activeClients().map((c) =>
                c.world(
                    `mock.fireEvent(${luaQuote(eventName)}, ${luaQuote(msg)}, ${luaQuote(sender)}, "Common", "", ${luaQuote(sender)}, "", 0, 0, "", 0, 1, "Player-16001-00000002")`,
                ),
            ),
        );
        appendLog("system", `[Peer ${channel}] ${sender}: ${msg}`);
        peerMessageInput.value = "";
    } catch (err) {
        appendLog("error", `Peer chat failed: ${err.message}`);
    }
});

document.querySelectorAll("[data-peer-emote]").forEach((btn) => {
    btn.addEventListener("click", async () => {
        const sender = peerSenderInput.value.trim() || "Elara-Camelot";
        const emote = btn.dataset.peerEmote;
        try {
            await Promise.all(
                activeClients().map((c) =>
                    c.world(
                        `mock.fireEvent("CHAT_MSG_EMOTE", ${luaQuote(emote)}, ${luaQuote(sender)}, "", "", ${luaQuote(sender)}, "", 0, 0, "", 0, 1, "Player-16001-00000002")`,
                    ),
                ),
            );
            appendLog("system", `[Peer EMOTE] ${sender} ${emote}`);
        } catch (err) {
            appendLog("error", `Peer emote failed: ${err.message}`);
        }
    });
});

addonMsgForm.addEventListener("submit", async (e) => {
    e.preventDefault();
    const prefix = addonPrefixInput.value.trim();
    const channel = addonChannelSelect.value;
    const sender = addonSenderInput.value.trim() || "Elara-Camelot";
    const payload = addonPayloadInput.value;
    if (!prefix) return;
    try {
        await Promise.all(activeClients().map((c) => c.receiveAddonMessage(prefix, payload, channel, sender)));
        appendLog("system", `Injected CHAT_MSG_ADDON [${channel}] ${prefix} from ${sender}: ${payload}`);
    } catch (err) {
        appendLog("error", `Addon message failed: ${err.message}`);
    }
});

const SOCIAL_ACTIONS = {
    formParty: `mock.leaveGroup()
mock.addToGroup(mock.spawnUnit({ name = "Elara", class = "PRIEST", level = 20, reaction = "friendly" }))
mock.addToGroup(mock.spawnUnit({ name = "Borin", class = "HUNTER", level = 19, reaction = "friendly" }))
mock.addToGroup(mock.spawnUnit({ name = "Vex", class = "ROGUE", level = 18, reaction = "friendly" }))
mock.addToGroup(mock.spawnUnit({ name = "Zul", class = "MAGE", level = 20, reaction = "friendly" }))
print("Formed 5-player party (Elara, Borin, Vex, Zul)")`,
    leaveParty: `mock.leaveGroup(); print("Left party")`,
    joinGuild: `mock.joinGuild({
    name = "Cozy Guild",
    members = {
        { name = "Elara", class = "PRIEST", level = 20, online = true, zone = "Stormwind City" },
        { name = "Borin", class = "HUNTER", level = 19, online = true, zone = "Westfall" },
    }
})
print("Joined Cozy Guild")`,
    lootRoll: `mock.defineItem(5191, { name = "Cruel Barb", quality = 3, icon = 135346 })
local id = mock.startLootRoll({ item = 5191, rollTime = 60 })
print("Started loot roll #" .. tostring(id) .. " for [Cruel Barb]")`,
};

document.querySelectorAll("[data-social-action]").forEach((btn) => {
    btn.addEventListener("click", async () => {
        const key = btn.dataset.socialAction;
        if (key === "linkABParty") {
            await linkABParty();
            return;
        }
        const lua = SOCIAL_ACTIONS[key];
        if (!lua) return;
        try {
            await Promise.all(activeClients().map((c) => c.world(lua)));
        } catch (err) {
            appendLog("error", `Social action failed: ${err.message}`);
        }
    });
});

refreshOutboundBtn.addEventListener("click", refreshOutboundMessages);

runLuaBtn.addEventListener("click", async () => {
    const code = luaInput.value.trim();
    if (!code) return;
    try {
        await Promise.all(activeClients().map((c) => c.world(code)));
        await refreshOutboundMessages();
    } catch (err) {
        appendLog("error", `Lua error: ${err.message}`);
    }
});

clearLuaBtn.addEventListener("click", () => {
    luaInput.value = "";
});

luaInput.addEventListener("keydown", (e) => {
    if ((e.ctrlKey || e.metaKey) && e.key === "Enter") {
        e.preventDefault();
        runLuaBtn.click();
    }
});

document.querySelectorAll("[data-snippet]").forEach((btn) => {
    btn.addEventListener("click", () => {
        const code = LUA_SNIPPETS[btn.dataset.snippet];
        if (code) {
            luaInput.value = code;
            runLuaBtn.click();
        }
    });
});

blizzardUiBtn.addEventListener("click", async () => {
    if (blizzardUiLoaded) return;
    blizzardUiBtn.disabled = true;
    showOverlay("Downloading Blizzard Camelot UI (cached by browser)…", "BOTH");
    try {
        await Promise.all(allClients().map((c) => c.loadBlizzardUI({ flavor: "camelot" })));
        blizzardUiLoaded = true;
        blizzardUiBtn.textContent = "Blizzard UI Loaded";
        appendLog("system", "Blizzard Camelot UI loaded. Restarting addon…");
        await loadAndRunAddon(currentAddon);
    } catch (err) {
        blizzardUiBtn.disabled = false;
        appendLog("error", `Failed to load Blizzard UI: ${err.message}`);
        hideOverlay("BOTH");
    }
});

wowFolderBtn.addEventListener("click", async () => {
    if (typeof window.showDirectoryPicker !== "function") {
        appendLog("error", "Folder picker requires Chrome or Edge (File System Access API).");
        return;
    }
    try {
        const handle = await window.showDirectoryPicker({ id: "wow-forever-install", mode: "read" });
        showOverlay("Indexing local World of Warcraft folder…", "BOTH");
        const results = await Promise.all(allClients().map((c) => c.useInstallation(handle, { flavor: "camelot" })));
        const res = results[0];
        appendLog("system", `Linked WoW installation (${res.product || "camelot"}, ${res.files} files). Reloading…`);
        await loadAndRunAddon(currentAddon);
    } catch (err) {
        if (err.name !== "AbortError") {
            appendLog("error", `Failed to link WoW folder: ${err.message}`);
        }
        hideOverlay("BOTH");
    }
});

screenshotBtn.addEventListener("click", async () => {
    try {
        const c = primaryClient();
        const blob = await c.snapshot(2);
        const url = URL.createObjectURL(blob);
        const a = document.createElement("a");
        a.href = url;
        a.download = `${(currentAddon || "sandbox").toLowerCase()}-${c.playerName.toLowerCase()}.png`;
        a.click();
        setTimeout(() => URL.revokeObjectURL(url), 5000);
        appendLog("system", `Saved 2x PNG screenshot (${a.download}).`);
    } catch (err) {
        appendLog("error", `Screenshot failed: ${err.message}`);
    }
});

// Boot sequence
async function init() {
    try {
        showOverlay("Initializing @wowlua/web WebAssembly engine…", "A");
        const [cfgRes, addonsRes] = await Promise.all([
            fetch("/api/config"),
            fetch("/api/addons"),
        ]);
        const cfg = await cfgRes.json();
        const { addons } = await addonsRes.json();

        if (!cfg.hasWowluaWeb) {
            showOverlay("@wowlua/web is not installed. Run 'npm install' inside sandbox/ and reload.", "A");
            setStatus("Missing @wowlua/web", "error");
            return;
        }

        backendName = await clientA.attachCanvas(canvasA);
        const ver = await clientA.call("version");
        appendLog("system", `wowlua v${ver} ready (renderer: ${backendName}).`);

        addonSelect.innerHTML = "";
        for (const a of addons) {
            const opt = document.createElement("option");
            opt.value = a.name;
            opt.textContent = `${a.name} (v${a.version})`;
            addonSelect.appendChild(opt);
        }

        const queryAddon = new URLSearchParams(window.location.search).get("addon");
        const initial = [queryAddon, cfg.defaultAddon, "Azerotchi", addons[0]?.name]
            .find((name) => name && addons.some((a) => a.name.toLowerCase() === name.toLowerCase()));
        const resolved = addons.find((a) => a.name.toLowerCase() === (initial || "").toLowerCase())?.name;

        if (resolved) {
            addonSelect.value = resolved;
            await loadAndRunAddon(resolved);
        } else {
            hideOverlay("A");
            setStatus("No addons found", "error");
        }
    } catch (err) {
        appendLog("error", `Init failed: ${err.message}`);
        showOverlay(`Initialization failed: ${err.message}`, "A");
        setStatus("Init error", "error");
    }
}

init();
