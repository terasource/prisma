"use strict";

const { spawn } = require("node:child_process");
const { setTimeout: delay } = require("node:timers/promises");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const [kind, extension, profile, fixtureUrl, logPath] = process.argv.slice(2);
if (Object.keys(os.networkInterfaces()).some(name => name !== "lo")
        || !path.basename(path.dirname(profile)).startsWith("prizma-dock-smoke-")
        || process.env.HOME !== path.join(path.dirname(profile), "home")
        || new URL(fixtureUrl).hostname !== "127.0.0.1") {
    throw new Error("Browser fixture requires a disposable home and loopback-only network");
}
const log = fs.openSync(logPath, "w");
const children = [];
let requestId = 0;

function browser(args, pipe = false) {
    const proc = spawn(kind === "chrome" ? "google-chrome-stable" : "firefox", args,
        { stdio: pipe ? ["ignore", log, log, "pipe", "pipe"] : ["ignore", log, log] });
    children.push(proc);
    return proc;
}

function client(send, listen) {
    const requests = new Map();
    listen(response => {
        const callback = requests.get(response.id);
        if (callback) {
            requests.delete(response.id);
            callback(response.error ? new Error(JSON.stringify(response)) : null, response.result);
        }
    });
    return (method, params) => new Promise((resolve, reject) => {
        const id = ++requestId;
        const timer = setTimeout(() => {
            requests.delete(id);
            reject(new Error(method + " timed out"));
        }, 7000);
        requests.set(id, (error, result) => {
            clearTimeout(timer);
            if (error) reject(error); else resolve(result);
        });
        send(JSON.stringify({ id, method, params }));
    });
}

async function runChrome() {
    // Tests start in a private network namespace with a synthetic local page only.
    const proc = browser(["--headless", "--no-sandbox", "--disable-dev-shm-usage", "--disable-gpu",
        "--disable-background-networking", "--disable-component-update", "--no-first-run",
        "--remote-debugging-pipe", "--enable-unsafe-extension-debugging", "--user-data-dir=" + profile], true);
    const call = client(frame => proc.stdio[3].write(frame + "\0"), receive => {
        let pending = "";
        proc.stdio[4].on("data", chunk => {
            pending += chunk;
            let separator;
            while ((separator = pending.indexOf("\0")) >= 0) {
                if (separator) receive(JSON.parse(pending.slice(0, separator)));
                pending = pending.slice(separator + 1);
            }
        });
    });
    proc.stdio[3].on("error", () => {});
    await call("Extensions.loadUnpacked", { path: extension });
    await call("Target.createTarget", { url: fixtureUrl });
}

async function runFirefox() {
    browser(["--headless", "--no-remote", "--profile", profile, "--remote-debugging-port", "0"]);
    let address;
    for (let i = 0; i < 80 && !address; ++i) {
        address = fs.readFileSync(logPath, "utf8").match(/WebDriver BiDi listening on (ws:\/\/127\.0\.0\.1:\d+)/)?.[1];
        if (!address) await delay(100);
    }
    if (!address) throw new Error("Firefox did not start its private local BiDi endpoint");
    const ws = new WebSocket(address + "/session");
    await new Promise((resolve, reject) => {
        ws.addEventListener("open", resolve, { once: true });
        ws.addEventListener("error", reject, { once: true });
    });
    const call = client(frame => ws.send(frame), receive => {
        ws.addEventListener("message", event => receive(JSON.parse(event.data)));
    });
    await call("session.new", { capabilities: {} });
    await call("webExtension.install", { extensionData: { type: "path", path: extension } });
    const tab = await call("browsingContext.create", { type: "tab" });
    await call("browsingContext.navigate", { context: tab.context, url: fixtureUrl, wait: "complete" });
}

process.on("SIGTERM", () => {
    for (const proc of children) proc.kill();
    process.exit(0);
});
(async () => {
    try {
        await (kind === "chrome" ? runChrome() : runFirefox());
        console.log("READY");
        // Keep the test browser alive until the harness reads from the native host.
        await delay(20000);
    } catch (error) {
        console.error(error.message);
        process.exitCode = 1;
    } finally {
        for (const proc of children) proc.kill();
    }
})();
