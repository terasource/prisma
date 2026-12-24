const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const { once } = require("node:events");
const fs = require("node:fs/promises");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const { test } = require("node:test");
const { setTimeout: delay } = require("node:timers/promises");
const { runInNewContext } = require("node:vm");

const root = path.join(__dirname, "..");
const host = path.join(root, "integration", "browser_host.py");
const extension = path.join(root, "integration", "browser", "background.js");

function event() {
    const listeners = [];
    return { addListener: fn => listeners.push(fn), emit: value => listeners.forEach(fn => fn(value)) };
}

async function bridge(t, kind, getAll) {
    const runtime = await fs.mkdtemp(path.join(os.tmpdir(), "prizma-extension-"));
    const argument = kind === "firefox" ? "prizma-tabs@local" : "chrome-extension://fixture/";
    const process = spawn("python3", [host, argument], { env: { XDG_RUNTIME_DIR: runtime } });
    const exit = once(process, "exit");
    t.after(async () => {
        if (process.exitCode === null && !process.signalCode)
            process.kill();
        await exit;
        await fs.rm(runtime, { recursive: true, force: true });
    });
    process.stdin.on("error", () => {}); // A killed fixture may still have a reply in flight.
    const messages = event();
    const port = {
        onMessage: messages,
        onDisconnect: event(),
        postMessage(message) {
            const payload = Buffer.from(JSON.stringify(message));
            const header = Buffer.alloc(4);
            os.endianness() === "LE" ? header.writeUInt32LE(payload.length) : header.writeUInt32BE(payload.length);
            process.stdin.write(Buffer.concat([header, payload]));
        },
    };
    const api = {
        runtime: {
            onStartup: event(),
            connectNative(name) {
                assert.equal(name, "app.prizma.tabs");
                return port;
            },
        },
        alarms: { onAlarm: event(), create() {}, clear() {} },
        windows: { getAll },
    };
    runInNewContext(await fs.readFile(extension, "utf8"),
        { [kind === "firefox" ? "browser" : "chrome"]: api, URL }, { filename: extension });

    let input = Buffer.alloc(0);
    process.stdout.on("data", chunk => {
        input = Buffer.concat([input, chunk]);
        while (input.length >= 4) {
            const size = os.endianness() === "LE" ? input.readUInt32LE() : input.readUInt32BE();
            if (input.length < 4 + size)
                break;
            messages.emit(JSON.parse(input.subarray(4, 4 + size).toString()));
            input = input.subarray(4 + size);
        }
    });

    const directory = path.join(runtime, "prizma-tabs");
    const end = Date.now() + 2500;
    let endpoint;
    do {
        const files = await fs.readdir(directory).catch(error => {
            if (error.code !== "ENOENT") throw error;
            return [];
        });
        endpoint = files.find(name => name.startsWith(kind + ".") && name.endsWith(".sock"));
        if (!endpoint)
            await delay(10);
    } while (!endpoint && Date.now() < end);
    assert.ok(endpoint, "isolated host should expose the requested browser kind");

    return () => new Promise((resolve, reject) => {
        const client = net.createConnection(path.join(directory, endpoint));
        const pieces = [];
        client.setTimeout(2500, () => client.destroy(new Error("timed out reading fixture snapshot")));
        client.on("data", part => pieces.push(part));
        client.on("error", reject);
        client.on("end", () => {
            const contents = Buffer.concat(pieces).toString();
            try {
                resolve(contents ? JSON.parse(contents) : null);
            } catch (error) {
                reject(error);
            }
        });
    });
}

test("Chrome extension shares only valid web tabs with the real on-demand host", async t => {
    let requests = 0;
    const snapshot = await bridge(t, "chrome", async options => {
        ++requests;
        assert.equal(options.populate, true);
        assert.deepEqual(Array.from(options.windowTypes), ["normal"]);
        return [
            { left: 20, top: 40, width: 800, height: 500, tabs: [
                { active: true, title: "Private internal title", url: "chrome://settings/" },
                { url: "https://example.test/project" },
                { url: "https://user:password@example.test/" },
                { url: "file:///example/private.txt" },
                { incognito: true, url: "https://private.test/tab" },
            ] },
            { incognito: true, tabs: [{ url: "https://private.test/window" }] },
            { tabs: [{ url: "about:blank" }] },
            { tabs: [{ active: true, title: "Private previous page",
                url: "chrome://settings/", pendingUrl: "https://example.test/loading" }] },
            { tabs: [{ active: true, title: "Workspace document", url: "https://example.test/document" }] },
        ];
    });
    assert.equal(requests, 0, "browser inspection must wait for an explicit request");
    const reply = await snapshot();
    assert.equal(requests, 1);
    assert.equal(reply.kind, "chrome");
    assert.deepEqual(reply.windows, [{
        x: 20, y: 40, width: 800, height: 500, title: "", urls: ["https://example.test/project"],
    }, {
        title: "", urls: ["https://example.test/loading"],
    }, {
        title: "Workspace document", urls: ["https://example.test/document"],
    }]);
});

test("Firefox host recovers after a silent or failed browser query without using a stale reply", async t => {
    let calls = 0;
    let releaseStale;
    const slow = new Promise(resolve => { releaseStale = resolve; });
    const snapshot = await bridge(t, "firefox", async () => {
        ++calls;
        if (calls === 1)
            return slow;
        if (calls === 2)
            throw new Error("fake browser unavailable");
        return [{ tabs: [{ url: "https://new.example/project" }] }];
    });
    assert.equal(await snapshot(), null, "unresponsive browser must not block the panel indefinitely");
    releaseStale([{ tabs: [{ url: "https://old.example/project" }] }]);
    const failed = await snapshot();
    assert.equal(failed.kind, "firefox");
    assert.equal(failed.ok, false);
    assert.equal(failed.windows, undefined);
    const recovered = await snapshot();
    assert.equal(recovered.ok, true);
    assert.deepEqual(recovered.windows.flatMap(window => window.urls), ["https://new.example/project"]);
});
