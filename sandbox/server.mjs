import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_REPO_ROOT = path.resolve(__dirname, "..");

function parseArgs(argv) {
    const opts = {
        port: Number(process.env.SANDBOX_PORT || 4173),
        host: process.env.SANDBOX_HOST || "127.0.0.1",
        repoRoot: process.env.SANDBOX_REPO_ROOT
            ? path.resolve(process.env.SANDBOX_REPO_ROOT)
            : DEFAULT_REPO_ROOT,
        defaultAddon: process.env.SANDBOX_ADDON || "",
    };
    for (let i = 0; i < argv.length; i++) {
        const arg = argv[i];
        if ((arg === "--port" || arg === "-p") && argv[i + 1]) {
            opts.port = Number(argv[++i]);
        } else if (arg === "--host" && argv[i + 1]) {
            opts.host = argv[++i];
        } else if (arg === "--repo" && argv[i + 1]) {
            opts.repoRoot = path.resolve(argv[++i]);
        } else if (arg === "--addon" && argv[i + 1]) {
            opts.defaultAddon = argv[++i];
        }
    }
    return opts;
}

const OPTS = parseArgs(process.argv.slice(2));
const PUBLIC_DIR = path.join(__dirname, "public");
const WOWLUA_WEB_DIR = path.join(__dirname, "node_modules", "@wowlua", "web");

const MIME_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "application/javascript; charset=utf-8",
    ".mjs": "application/javascript; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".wasm": "application/wasm",
    ".png": "image/png",
    ".svg": "image/svg+xml",
    ".ico": "image/x-icon",
};

const TEXT_EXTENSIONS = new Set([".lua", ".xml", ".toc", ".txt", ".json", ".md"]);

const SANDBOX_BOOT_LUA = `-- Injected by WoW: Forever Sandbox (not part of the addon source)
local function ensureFont(name, size, r, g, b)
    local fo = _G[name] or (CreateFont and CreateFont(name))
    if fo then
        _G[name] = fo
        if fo.SetFont then pcall(fo.SetFont, fo, "Fonts\\\\FRIZQT__.TTF", size, "") end
        if fo.SetTextColor and r then pcall(fo.SetTextColor, fo, r, g, b, 1.0) end
    end
end

ensureFont("GameFontNormal", 12, 1.0, 0.82, 0.0)
ensureFont("GameFontNormalSmall", 10, 1.0, 0.82, 0.0)
ensureFont("GameFontNormalLarge", 15, 1.0, 0.82, 0.0)
ensureFont("GameFontHighlight", 12, 1.0, 1.0, 1.0)
ensureFont("GameFontHighlightSmall", 10, 1.0, 1.0, 1.0)
ensureFont("GameFontHighlightLarge", 15, 1.0, 1.0, 1.0)
ensureFont("GameFontDisable", 12, 0.5, 0.5, 0.5)
ensureFont("GameFontDisableSmall", 10, 0.5, 0.5, 0.5)
ensureFont("ChatFontNormal", 12, 1.0, 1.0, 1.0)
ensureFont("NumberFontNormal", 12, 1.0, 1.0, 1.0)

-- Mirror DEFAULT_CHAT_FRAME:AddMessage to sandbox output when Blizzard UI isn't loaded
if not _G.DEFAULT_CHAT_FRAME then
    local chatFrame = CreateFrame("Frame", "DEFAULT_CHAT_FRAME", UIParent)
    function chatFrame:AddMessage(msg, r, g, b)
        print("[CHAT] " .. tostring(msg))
    end
    _G.DEFAULT_CHAT_FRAME = chatFrame
elseif _G.DEFAULT_CHAT_FRAME.AddMessage and not _G.__POBSandboxChatHooked then
    _G.__POBSandboxChatHooked = true
    local orig = _G.DEFAULT_CHAT_FRAME.AddMessage
    _G.DEFAULT_CHAT_FRAME.AddMessage = function(self, msg, ...)
        print("[CHAT] " .. tostring(msg))
        return orig(self, msg, ...)
    end
end
`;

function parseToc(tocPath, fallbackName) {
    const raw = fs.readFileSync(tocPath, "utf8");
    const meta = {
        title: fallbackName,
        version: "0.1.0",
        author: "P-OB",
        notes: "",
        interface: "16001",
        savedVariables: [],
        savedVariablesPerChar: [],
        files: [],
    };
    for (const rawLine of raw.split(/\r?\n/)) {
        const line = rawLine.trim();
        if (!line) continue;
        if (line.startsWith("##")) {
            const match = line.match(/^##\s*([^:]+?)\s*:\s*(.*)$/);
            if (!match) continue;
            const key = match[1].trim().toLowerCase();
            const val = match[2].trim();
            if (key === "title") meta.title = val;
            else if (key === "version") {
                const v = val.match(/\d+\.\d+\.\d+/);
                if (v) meta.version = v[0];
            } else if (key === "author") meta.author = val;
            else if (key === "notes") meta.notes = val;
            else if (key === "interface") meta.interface = val;
            else if (key === "savedvariables") {
                meta.savedVariables.push(...val.split(",").map((s) => s.trim()).filter(Boolean));
            } else if (key === "savedvariablespercharacter") {
                meta.savedVariablesPerChar.push(...val.split(",").map((s) => s.trim()).filter(Boolean));
            }
            continue;
        }
        if (line.startsWith("#")) continue;
        meta.files.push(line.replace(/\\/g, "/"));
    }
    return meta;
}

function findTocFile(srcDir, addonName) {
    const exact = path.join(srcDir, `${addonName}.toc`);
    if (fs.existsSync(exact)) return exact;
    const entries = fs.readdirSync(srcDir).filter((f) => f.toLowerCase().endsWith(".toc")).sort();
    return entries.length > 0 ? path.join(srcDir, entries[0]) : null;
}

function listAddons() {
    const addonsDir = path.join(OPTS.repoRoot, "addons");
    if (!fs.existsSync(addonsDir)) return [];
    const results = [];
    for (const entry of fs.readdirSync(addonsDir, { withFileTypes: true })) {
        if (!entry.isDirectory()) continue;
        const srcDir = path.join(addonsDir, entry.name, "src");
        if (!fs.existsSync(srcDir)) continue;
        const tocPath = findTocFile(srcDir, entry.name);
        if (!tocPath) continue;
        const meta = parseToc(tocPath, entry.name);
        results.push({
            name: entry.name,
            title: meta.title,
            version: meta.version,
            notes: meta.notes,
            interface: meta.interface,
            fileCount: meta.files.length,
            hasTextures: fs.existsSync(path.join(srcDir, "Textures")),
        });
    }
    return results.sort((a, b) => a.name.localeCompare(b.name));
}

function walkDir(dir, prefix, onFile, skipNames = new Set()) {
    if (!fs.existsSync(dir)) return;
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        if (skipNames.has(entry.name)) continue;
        const fullPath = path.join(dir, entry.name);
        const relPath = prefix ? `${prefix}/${entry.name}` : entry.name;
        if (entry.isDirectory()) {
            walkDir(fullPath, relPath, onFile, skipNames);
        } else if (entry.isFile()) {
            onFile(fullPath, relPath);
        }
    }
}

function bundleAddon(addonName) {
    if (!/^[A-Za-z0-9_-]+$/.test(addonName)) {
        return null;
    }
    const srcDir = path.join(OPTS.repoRoot, "addons", addonName, "src");
    if (!fs.existsSync(srcDir)) return null;
    const tocPath = findTocFile(srcDir, addonName);
    if (!tocPath) return null;

    const meta = parseToc(tocPath, addonName);
    const files = {};
    const binaryFiles = {};
    const skipAddonNonRuntime = new Set(["Types.lua", "tests"]);

    walkDir(
        srcDir,
        "src",
        (fullPath, relPath) => {
            if (relPath.startsWith("src/Libs/")) return;
            const ext = path.extname(fullPath).toLowerCase();
            if (TEXT_EXTENSIONS.has(ext)) {
                files[relPath] = fs.readFileSync(fullPath, "utf8");
            } else {
                const assetPath = relPath.replace(/^src\//, "");
                binaryFiles[assetPath] = fs.readFileSync(fullPath).toString("base64");
            }
        },
        skipAddonNonRuntime,
    );

    // Resolve embedded libs referenced in the TOC directly from repo libs/
    const repoLibs = path.join(OPTS.repoRoot, "libs");
    const includedLibs = new Set();
    for (const rel of meta.files) {
        const libMatch = rel.match(/^Libs\/([^/]+)\//);
        if (!libMatch) continue;
        const libName = libMatch[1];
        if (includedLibs.has(libName)) continue;
        includedLibs.add(libName);
        const libSrc = path.join(repoLibs, libName);
        if (fs.existsSync(libSrc)) {
            walkDir(
                libSrc,
                `src/Libs/${libName}`,
                (fullPath, relPath) => {
                    const ext = path.extname(fullPath).toLowerCase();
                    if (TEXT_EXTENSIONS.has(ext)) {
                        files[relPath] = fs.readFileSync(fullPath, "utf8");
                    } else {
                        const assetPath = relPath.replace(/^src\//, "");
                        binaryFiles[assetPath] = fs.readFileSync(fullPath).toString("base64");
                    }
                },
                skipAddonNonRuntime,
            );
        }
    }

    files["src/_sandbox_boot.lua"] = SANDBOX_BOOT_LUA;

    const loadOrder = ["src/_sandbox_boot.lua", ...meta.files.map((f) => `src/${f}`)];
    const assetPaths = Object.keys(binaryFiles);
    const addonSection = { title: meta.title };
    if (meta.savedVariables.length > 0) {
        addonSection["saved-variables"] = meta.savedVariables;
    }
    if (meta.savedVariablesPerChar.length > 0) {
        addonSection["saved-variables-per-character"] = meta.savedVariablesPerChar;
    }

    const buildSection = { "load-order": loadOrder };
    if (assetPaths.length > 0) {
        buildSection.assets = assetPaths;
    }

    const manifest = {
        package: {
            name: addonName.toLowerCase(),
            version: meta.version,
            authors: [meta.author],
            wowlua: "^0.13",
        },
        addon: addonSection,
        flavors: { camelot: {} },
        check: { lua: true },
        build: buildSection,
    };

    files["wowlua.json"] = JSON.stringify(manifest, null, 2);

    return {
        name: addonName,
        title: meta.title,
        version: meta.version,
        notes: meta.notes,
        savedVariables: meta.savedVariables,
        savedVariablesPerChar: meta.savedVariablesPerChar,
        loadOrder,
        includedLibs: Array.from(includedLibs),
        files,
        binaryFiles,
        loadedAt: new Date().toISOString(),
    };
}

function sendJson(res, status, data) {
    const body = JSON.stringify(data);
    res.writeHead(status, {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": "no-store",
        "Cross-Origin-Opener-Policy": "same-origin",
        "Cross-Origin-Embedder-Policy": "require-corp",
    });
    res.end(body);
}

function serveStaticFile(res, baseDir, relPath) {
    const safeRel = path.normalize(relPath).replace(/^(\.\.(\/|\\|$))+/, "");
    const fullPath = path.join(baseDir, safeRel);
    if (!fullPath.startsWith(baseDir) || !fs.existsSync(fullPath) || !fs.statSync(fullPath).isFile()) {
        res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
        res.end("Not found");
        return;
    }
    const ext = path.extname(fullPath).toLowerCase();
    const contentType = MIME_TYPES[ext] || "application/octet-stream";
    const cacheHeader = ext === ".wasm" ? "public, max-age=86400" : "no-store";
    res.writeHead(200, {
        "Content-Type": contentType,
        "Cache-Control": cacheHeader,
        "Cross-Origin-Opener-Policy": "same-origin",
        "Cross-Origin-Embedder-Policy": "require-corp",
        "Cross-Origin-Resource-Policy": "same-origin",
    });
    fs.createReadStream(fullPath).pipe(res);
}

function handleWatch(req, res, addonName) {
    if (!/^[A-Za-z0-9_-]+$/.test(addonName)) {
        sendJson(res, 400, { error: "Invalid addon name" });
        return;
    }
    const srcDir = path.join(OPTS.repoRoot, "addons", addonName, "src");
    if (!fs.existsSync(srcDir)) {
        sendJson(res, 404, { error: `Addon '${addonName}' not found` });
        return;
    }

    res.writeHead(200, {
        "Content-Type": "text/event-stream; charset=utf-8",
        "Cache-Control": "no-cache",
        Connection: "keep-alive",
        "Cross-Origin-Opener-Policy": "same-origin",
        "Cross-Origin-Embedder-Policy": "require-corp",
    });
    res.write(`data: ${JSON.stringify({ event: "connected", addon: addonName })}\n\n`);

    const watchers = [];
    let debounceTimer = null;
    const notify = (filename) => {
        if (debounceTimer) clearTimeout(debounceTimer);
        debounceTimer = setTimeout(() => {
            res.write(`data: ${JSON.stringify({ event: "changed", addon: addonName, file: filename || "" })}\n\n`);
        }, 180);
    };

    try {
        watchers.push(fs.watch(srcDir, { recursive: true }, (_type, filename) => notify(filename)));
    } catch {
        // Fallback when recursive watch isn't supported
        watchers.push(fs.watch(srcDir, (_type, filename) => notify(filename)));
    }

    const libsDir = path.join(OPTS.repoRoot, "libs");
    if (fs.existsSync(libsDir)) {
        try {
            watchers.push(fs.watch(libsDir, { recursive: true }, (_type, filename) => notify(`libs/${filename || ""}`)));
        } catch {
            // Optional
        }
    }

    const keepAlive = setInterval(() => res.write(": ping\n\n"), 20000);
    req.on("close", () => {
        clearInterval(keepAlive);
        if (debounceTimer) clearTimeout(debounceTimer);
        for (const w of watchers) {
            try { w.close(); } catch {}
        }
    });
}

const server = http.createServer((req, res) => {
    const parsed = new URL(req.url || "/", `http://${req.headers.host || "localhost"}`);
    let pathname;
    try {
        pathname = decodeURIComponent(parsed.pathname);
    } catch {
        return sendJson(res, 400, { error: "Malformed URL encoding" });
    }

    if (pathname === "/api/config") {
        return sendJson(res, 200, {
            repoRoot: OPTS.repoRoot,
            defaultAddon: OPTS.defaultAddon,
            hasWowluaWeb: fs.existsSync(path.join(WOWLUA_WEB_DIR, "pkg", "wowlua_web_bg.wasm")),
        });
    }

    if (pathname === "/api/addons") {
        return sendJson(res, 200, { addons: listAddons() });
    }

    const watchMatch = pathname.match(/^\/api\/addon\/([^/]+)\/watch$/);
    if (watchMatch) {
        return handleWatch(req, res, watchMatch[1]);
    }

    const addonMatch = pathname.match(/^\/api\/addon\/([^/]+)$/);
    if (addonMatch) {
        const bundle = bundleAddon(addonMatch[1]);
        if (!bundle) {
            return sendJson(res, 404, { error: `Addon '${addonMatch[1]}' not found` });
        }
        return sendJson(res, 200, bundle);
    }

    if (pathname.startsWith("/wowlua/")) {
        return serveStaticFile(res, WOWLUA_WEB_DIR, pathname.slice("/wowlua/".length));
    }

    const rel = pathname === "/" ? "index.html" : pathname.slice(1);
    return serveStaticFile(res, PUBLIC_DIR, rel);
});

server.listen(OPTS.port, OPTS.host, () => {
    const url = `http://${OPTS.host}:${OPTS.port}`;
    const addonHint = OPTS.defaultAddon ? `/?addon=${encodeURIComponent(OPTS.defaultAddon)}` : "";
    console.log(`WoW: Forever Sandbox running at ${url}${addonHint}`);
    console.log(`Serving addons from: ${path.join(OPTS.repoRoot, "addons")}`);
    if (!fs.existsSync(path.join(WOWLUA_WEB_DIR, "pkg", "wowlua_web_bg.wasm"))) {
        console.warn("WARNING: @wowlua/web is not installed yet. Run 'npm install' inside sandbox/.");
    }
});
