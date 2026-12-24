const api = typeof browser === "undefined" ? chrome : browser;

// Only web addresses that Prizma can reopen belong in a workspace snapshot.
function workspaceUrl(value) {
    if (typeof value !== "string" || !value || value.length > 4096)
        return "";
    try {
        const url = new URL(value);
        return (url.protocol === "https:" || url.protocol === "http:") && url.hostname
            && !url.username && !url.password ? value : "";
    } catch {
        return "";
    }
}

function snapshotWindows(browserWindows) {
    const windows = [];
    for (const window of browserWindows) {
        if (window.incognito)
            continue;
        const tabs = (window.tabs || []).filter(tab => !tab.incognito)
            .map(tab => ({ tab, url: workspaceUrl(tab.pendingUrl) || workspaceUrl(tab.url) }))
            .filter(entry => entry.url);
        if (!tabs.length)
            continue;
        const active = tabs.find(({ tab, url }) => tab.active && tab.url === url)?.tab;
        windows.push({
            x: window.left, y: window.top, width: window.width, height: window.height,
            // A window title or an uncommitted navigation could expose a page we excluded.
            title: active?.title || "",
            urls: tabs.map(entry => entry.url),
        });
    }
    return windows;
}

function connect() {
    const port = api.runtime.connectNative("app.prizma.tabs");
    port.onMessage.addListener(async request => {
        if (request.type !== "snapshot") return;
        try {
            const browserWindows = await api.windows.getAll({ populate: true, windowTypes: ["normal"] });
            port.postMessage({ id: request.id, ok: true, windows: snapshotWindows(browserWindows) });
        } catch {
            port.postMessage({ id: request.id, ok: false });
        }
    });
    port.onDisconnect.addListener(() => {
        void api.runtime.lastError;
        // Keep the wake-up independent of service-worker idle suspension.
        api.alarms.create("prizma-reconnect", { delayInMinutes: 0.5 });
    });
}

api.alarms.onAlarm.addListener(alarm => {
    if (alarm.name === "prizma-reconnect") connect();
});
api.runtime.onStartup.addListener(() => api.alarms.clear("prizma-reconnect"));
connect();
