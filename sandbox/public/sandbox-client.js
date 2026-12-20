// Clean wrapper around one @wowlua/web sandbox worker instance.
// Designed so Phase 2 can instantiate two SandboxClient instances side-by-side
// (Player A and Player B) and bridge addon messages & chat between them.

const KEY_MAP = {
    Enter: "ENTER",
    Escape: "ESCAPE",
    Tab: "TAB",
    Backspace: "BACKSPACE",
    " ": "SPACE",
    ArrowUp: "UP",
    ArrowDown: "DOWN",
    ArrowLeft: "LEFT",
    ArrowRight: "RIGHT",
    Delete: "DELETE",
    Home: "HOME",
    End: "END",
    PageUp: "PAGEUP",
    PageDown: "PAGEDOWN",
};

export function luaQuote(str) {
    const s = String(str ?? "");
    let out = '"';
    for (let i = 0; i < s.length; i++) {
        const ch = s[i];
        const code = s.charCodeAt(i);
        if (ch === "\\") {
            out += "\\\\";
        } else if (ch === '"') {
            out += '\\"';
        } else if (code < 32 || code === 127) {
            out += "\\" + String(code).padStart(3, "0");
        } else {
            out += ch;
        }
    }
    return out + '"';
}

export class SandboxClient {
    constructor(label = "Player A", playerName = "Hero") {
        this.label = label;
        this.playerName = playerName;
        this.worker = new Worker("/sandbox-worker.js", { type: "module" });
        this._nextId = 1;
        this._waiting = new Map();
        this._outputListeners = new Set();
        this._progressListeners = new Set();
        this._screenSize = null;
        this._inputBound = false;
        this._sentAddonCursor = 0;

        this.worker.addEventListener("message", (event) => {
            const m = event.data;
            if (m.output !== undefined) {
                for (const fn of this._outputListeners) fn(m.output);
                return;
            }
            if (m.progress !== undefined) {
                for (const fn of this._progressListeners) fn(...m.progress);
                return;
            }
            const pending = this._waiting.get(m.id);
            if (!pending) return;
            this._waiting.delete(m.id);
            if (m.error !== undefined) pending.reject(new Error(m.error));
            else pending.resolve(m.result);
        });
    }

    _ask(message, transfer = []) {
        const id = this._nextId++;
        return new Promise((resolve, reject) => {
            this._waiting.set(id, { resolve, reject });
            this.worker.postMessage({ id, ...message }, transfer);
        });
    }

    call(method, ...args) {
        if (method === "run") this._screenSize = null;
        return this._ask({ call: method, args });
    }

    onOutput(listener) {
        this._outputListeners.add(listener);
        return () => this._outputListeners.delete(listener);
    }

    onProgress(listener) {
        this._progressListeners.add(listener);
        return () => this._progressListeners.delete(listener);
    }

    async screenSize() {
        if (!this._screenSize) {
            this._screenSize = await this.call("screenSize");
        }
        return this._screenSize;
    }

    async attachCanvas(canvas) {
        const offscreen = canvas.transferControlToOffscreen();
        const backend = await this._ask({ canvas: offscreen }, [offscreen]);
        if (!this._inputBound) {
            this._bindCanvasInput(canvas);
            this._inputBound = true;
        }
        return backend;
    }

    resize(width, height) {
        this.worker.postMessage({ resize: [width, height] });
    }

    _bindCanvasInput(canvas) {
        const coords = async (event) => {
            const [w, h] = await this.screenSize();
            const rect = canvas.getBoundingClientRect();
            return {
                x: ((event.clientX - rect.left) / rect.width) * w,
                y: ((event.clientY - rect.top) / rect.height) * h,
            };
        };
        const send = (payload) => this.call("input", payload).catch(() => {});

        let hoverQueued = false;
        canvas.addEventListener("mousemove", async (event) => {
            if (hoverQueued) return;
            hoverQueued = true;
            requestAnimationFrame(() => { hoverQueued = false; });
            send({ action: "hover", ...(await coords(event)) });
        });

        canvas.addEventListener("mouseup", async (event) => {
            canvas.focus();
            const button = ["LeftButton", "MiddleButton", "RightButton"][event.button] ?? "LeftButton";
            send({ action: "click", button, ...(await coords(event)) });
        });

        canvas.addEventListener("contextmenu", (event) => event.preventDefault());

        if (!canvas.hasAttribute("tabindex")) canvas.tabIndex = 0;
        canvas.addEventListener("keydown", (event) => {
            event.preventDefault();
            if (event.key.length === 1 && !event.ctrlKey && !event.metaKey && !event.altKey) {
                this.call("input", { action: "type", text: event.key }).catch(() =>
                    send({ action: "key", key: event.key.toUpperCase() }),
                );
            } else {
                send({ action: "key", key: KEY_MAP[event.key] ?? event.key.toUpperCase() });
            }
        });
    }

    async loadBundle(bundle) {
        return this.call("loadBundle", bundle);
    }

    async run(opts = { flavor: "camelot", blizzardUI: false }) {
        this._sentAddonCursor = 0;
        return this.call("run", opts);
    }

    async drainSentAddonMessages() {
        const startIdx = this._sentAddonCursor + 1;
        const out = await this.world(`
            local msgs = mock.sentAddonMessages()
            local lines = {}
            for i = ${startIdx}, #msgs do
                local m = msgs[i]
                lines[#lines + 1] = table.concat({
                    tostring(i),
                    tostring(m.chatType or ""),
                    tostring(m.prefix or ""),
                    tostring(m.target or ""),
                    tostring(m.message or "")
                }, "\\t")
            end
            print("__DRAIN_ADDON__" .. tostring(#msgs) .. "\\n" .. table.concat(lines, "\\n"))
        `);
        const marker = (out || []).find((o) => o.text && o.text.startsWith("__DRAIN_ADDON__"));
        if (!marker) return [];
        const raw = marker.text.slice("__DRAIN_ADDON__".length);
        const lines = raw.split("\n");
        const total = Number(lines.shift()) || this._sentAddonCursor;
        this._sentAddonCursor = Math.max(this._sentAddonCursor, total);
        return lines.filter(Boolean).map((line) => {
            const [idx, chatType, prefix, target, ...rest] = line.split("\t");
            return {
                index: Number(idx) || 0,
                chatType,
                prefix,
                target,
                message: rest.join("\t"),
            };
        });
    }

    async stop() {
        return this.call("stop");
    }

    async slash(commandText) {
        const text = commandText.trim().startsWith("/") ? commandText.trim() : `/${commandText.trim()}`;
        return this.call("input", { action: "slash", text });
    }

    async world(luaCode) {
        return this.call("world", luaCode);
    }

    async setPaused(paused) {
        return this.call("setPaused", paused);
    }

    async setSpeed(speed) {
        return this.call("setSpeed", speed);
    }

    async stepFrame(ms = 1000 / 60) {
        return this.call("stepFrame", ms);
    }

    async skipSeconds(seconds) {
        return this.world(`mock.advanceTime(${Number(seconds) || 0})`);
    }

    async fireEvent(eventName, rawArgsLua = "") {
        const args = rawArgsLua.trim() ? `, ${rawArgsLua.trim()}` : "";
        return this.world(`mock.fireEvent(${luaQuote(eventName)}${args})`);
    }

    async receiveAddonMessage(prefix, message, chatType, sender) {
        return this.world(
            `mock.receiveAddonMessage(${luaQuote(prefix)}, ${luaQuote(message)}, ${luaQuote(chatType)}, ${luaQuote(sender)})`,
        );
    }

    async snapshot(scale = 2) {
        return this.call("snapshot", scale);
    }

    async loadBlizzardUI(opts = { flavor: "camelot" }) {
        return this.call("loadBlizzardUI", opts);
    }

    async useInstallation(source, opts = { flavor: "camelot" }) {
        return this.call("useInstallation", source, opts);
    }

    terminate() {
        this.worker.terminate();
    }
}
