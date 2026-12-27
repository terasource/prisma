const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { test } = require("node:test");
const { runInNewContext } = require("node:vm");
const path = require("node:path");

const rect = (x, y, width, height) => ({ x, y, width, height });
const monitor = (name, serialNumber, geometry) => ({ name, serialNumber, geometry, manufacturer: "Test", model: "Display" });
const left = monitor("DP-1", "left-123", rect(-1600, 0, 1600, 900));
const right = monitor("DP-2", "right-123", rect(0, 0, 1920, 1080));
const browser = (id, caption, output, geometry) => ({
    internalId: id, caption, output, frameGeometry: geometry, desktopFileName: "org.browser",
    managed: true, normalWindow: true, moveable: true, moveableAcrossScreens: true,
    resizeable: true, maximizable: true, maximizeMode: 0,
    setMaximize(vertical, horizontal) { this.maximizeMode = Number(vertical) | (Number(horizontal) << 1); },
});
const workspace = (windows, screens) => ({
    windowList: () => windows, screens, clientArea: (_area, output) => output.geometry,
    sendClientToScreen(window, output) { window.output = output; },
});

function script() {
    return runInNewContext(readFileSync(path.join(__dirname, "../src/kwin/window_layout.js"), "utf8")
        + "\n({ captureLayout, mappedGeometry, resumeGeometry, tileGeometry: typeof tileGeometry === 'function' ? tileGeometry : undefined, undoTileGeometry: typeof undoTileGeometry === 'function' ? undoTileGeometry : undefined, retrySameWindows, adaptSingleScreen, previewProfile, restoreLayout, restoreProfile: typeof restoreProfile === 'function' ? restoreProfile : undefined, windowMenu: typeof windowMenu === 'function' ? windowMenu : undefined, navigateWorkspace: typeof navigateWorkspace === 'function' ? navigateWorkspace : undefined })",
        { KWin: { MaximizeArea: 2 } });
}

test("lists app windows and desktops, then restores a minimized window on its desktop", () => {
    const api = script();
    const work = { id: "work", name: "İş" };
    const notes = { id: "notes", name: "Notlar" };
    const editor = { ...browser("editor", "Notlar", left, rect(0, 0, 600, 400)),
        desktops: [notes], minimized: true, activities: ["current"] };
    const terminal = { ...browser("terminal", "Terminal", right, rect(0, 0, 600, 400)), desktops: [work] };
    const dock = { ...terminal, internalId: "dock", skipTaskbar: true };
    const panel = { ...terminal, internalId: "panel", desktopFileName: "prizma-preview" };
    const otherActivity = { ...terminal, internalId: "other-activity", activities: ["other"] };
    const space = { ...workspace([editor, terminal, dock, panel, otherActivity], [left, right]),
        desktops: [work, notes], currentDesktop: work, currentActivity: "current", activeWindow: terminal };

    const menu = api.windowMenu(space);
    assert.equal(JSON.stringify(menu.windows.map(window => window.id)), '["terminal","editor"]');
    assert.equal(menu.windows[1].minimized, true);
    assert.equal(menu.windows[1].desktop, "Notlar");
    assert.equal(menu.desktops[0].current, true);

    assert.equal(api.navigateWorkspace(space, "focus-window", "editor").success, true);
    assert.equal(space.currentDesktop, notes);
    assert.equal(space.activeWindow, editor);
    assert.equal(editor.minimized, false);
    assert.equal(api.navigateWorkspace(space, "switch-desktop", "work").menu.desktops[0].current, true);
    assert.equal(api.navigateWorkspace(space, "focus-window", "dock").success, false);
});

function restore(api, space, saved) {
    let result;
    api.restoreLayout(space, saved, (_delay, next) => next(), value => { result = value; });
    return result;
}

test("focuses the matching Konsole window when multiple windows share a process", () => {
    const api = script();
    const first = { ...browser("one", "Shell — Konsole", left, rect(0, 0, 600, 400)),
        desktopFileName: "org.kde.konsole", pid: 51 };
    const target = { ...first, internalId: "two", caption: "Claude Code — Konsole", minimized: true };
    const unrelated = { ...target, internalId: "three", pid: 52 };
    const space = workspace([first, target, unrelated], [left]);
    assert.equal(api.navigateWorkspace(space, "focus-konsole", "", left, { pid: 51, title: "Unknown" }).success, false);
    assert.equal(api.navigateWorkspace(space, "focus-konsole", "", left, { pid: 51, title: "Claude Code" }).success, true);
    assert.equal(space.activeWindow, target);
    assert.equal(target.minimized, false);

    first.caption = target.caption;
    space.activeWindow = unrelated;
    target.minimized = true;
    assert.equal(api.navigateWorkspace(space, "focus-konsole", "", left, { pid: 51, title: "Claude Code" }).success, false);
    assert.equal(space.activeWindow, unrelated, "ambiguous titles must not change the foreground window");
    assert.equal(target.minimized, true);
});

test("returns focus only to a window that is still on show", () => {
    const api = script();
    const editor = { ...browser("editor", "Notlar", left, rect(0, 0, 600, 400)) };
    const space = workspace([editor], [left]);
    assert.equal(api.navigateWorkspace(space, "return-focus", "editor", left).success, true);
    assert.equal(space.activeWindow, editor);
    editor.minimized = true;
    space.activeWindow = null;
    assert.equal(api.navigateWorkspace(space, "return-focus", "editor", left).success, false);
    assert.equal(space.activeWindow, null);
    assert.equal(editor.minimized, true);
});

test("closes only the requested window and focuses an application by name", () => {
    const api = script();
    const t3 = { ...browser("t3", "T3 Code", left, rect(0, 0, 600, 400)), desktopFileName: "com.t3tools.T3Code", minimized: true };
    const notes = { ...browser("notes", "Notlar", left, rect(0, 0, 600, 400)) };
    const closed = [];
    for (const window of [t3, notes])
        window.closeWindow = () => closed.push(window.internalId);
    const space = workspace([t3, notes], [left]);
    space.activeWindow = notes;

    assert.equal(api.navigateWorkspace(space, "focus-application", "", left, { names: ["com.t3tools.t3code"] }).success, true);
    assert.equal(space.activeWindow, t3);
    assert.equal(t3.minimized, false);
    assert.equal(api.navigateWorkspace(space, "focus-application", "", left, { names: ["missing"] }).success, false);

    const result = api.navigateWorkspace(space, "close-window", "notes", left);
    assert.equal(result.success, true);
    assert.equal(JSON.stringify(result.menu.windows.map(window => window.id)), '["t3"]');
    assert.equal(api.navigateWorkspace(space, "close-window", "missing", left).success, false);
    assert.deepEqual(closed, ["notes"]);
});

test("minimizes only the asked window", () => {
    const api = script();
    const win = browser("same", "Docs", left, rect(-1540, 50, 700, 600));
    const space = workspace([win], [left, right]);
    const id = api.windowMenu(space, left).windows[0].id;
    assert.equal(api.navigateWorkspace(space, "minimize-window", "missing", left).success, false);
    assert.equal(Boolean(win.minimized), false);
    assert.equal(api.navigateWorkspace(space, "minimize-window", id, left).success, true);
    assert.equal(win.minimized, true);
});

test("restores both axes and size on a monitor whose global origin changed", () => {
    const api = script();
    const win = browser("same", "Docs", left, rect(-1540, 50, 700, 600));
    const saved = api.captureLayout(workspace([win], [left, right]));
    const movedMonitor = monitor("DP-4", "left-123", rect(1920, 120, 1600, 900));
    win.output = right;
    win.frameGeometry = rect(320, 340, 800, 400);

    const result = restore(api, workspace([win], [right, movedMonitor]), saved);
    assert.equal(result.restored, 1);
    assert.equal(win.output, movedMonitor);
    assert.equal(JSON.stringify(win.frameGeometry), JSON.stringify(rect(1980, 170, 700, 600)));
});

test("uses live identities before title or app fallback and skips ambiguous windows", () => {
    const api = script();
    const first = browser("old-first", "Shared", left, rect(-1500, 50, 500, 400));
    const second = browser("still-open", "Other", left, rect(-900, 50, 500, 400));
    const saved = api.captureLayout(workspace([first, second], [left]));
    const candidates = [
        second,
        browser("new-a", "Shared", left, rect(-1400, 300, 600, 400)),
        browser("new-b", "Shared", left, rect(-800, 300, 600, 400)),
    ];
    second.caption = "Shared";
    second.frameGeometry = rect(-500, 200, 400, 500);
    const result = restore(api, workspace(candidates, [left]), saved);
    assert.equal(result.restored, 1);
    assert.equal(result.unmatched, 1);
    assert.equal(second.frameGeometry.x, -900);
    assert.equal(candidates[1].frameGeometry.x, -1400);
    assert.equal(candidates[2].frameGeometry.x, -800);
});

test("skips unplugged monitors and excludes desktop surfaces", () => {
    const api = script();
    const win = browser("same", "Docs", left, rect(-1500, 50, 700, 600));
    const dock = { ...win, internalId: "dock", normalWindow: false };
    const saved = api.captureLayout(workspace([win, dock], [left, right]));
    assert.equal(saved.length, 1);
    const original = rect(320, 340, 800, 400);
    win.output = right;
    win.frameGeometry = original;

    const result = restore(api, workspace([win, dock], [right]), saved);
    assert.equal(result.restored, 0);
    assert.equal(result.missingOutput, 1);
    assert.deepEqual(win.frameGeometry, original);
});

test("scales layout after a resolution change and reports geometry the client declined", () => {
    const api = script();
    const win = browser("same", "Docs", right, rect(192, 108, 960, 540));
    const saved = api.captureLayout(workspace([win], [right]));
    const lowerResolution = monitor("DP-2", "right-123", rect(0, 0, 1280, 720));
    win.output = lowerResolution;
    const result = restore(api, workspace([win], [lowerResolution]), saved);
    assert.equal(result.restored, 1);
    assert.equal(JSON.stringify(win.frameGeometry), JSON.stringify(rect(128, 72, 640, 360)));

    Object.defineProperty(win, "frameGeometry", { get: () => rect(0, 0, 300, 300), set() {} });
    assert.equal(restore(api, workspace([win], [lowerResolution]), saved).constrained, 1);
});

function reopen(api, space, layout, spawn, currentContent, contentOnly = false) {
    const jobs = [];
    const requests = [];
    let result;
    function later(delay, callback) { jobs.push({ at: now + delay, callback }); }
    let now = 0;
    api.restoreProfile(space, layout, later, (entry, anotherWindow, reply) => {
        requests.push({ app: entry.app, desktopId: entry.desktopId, anotherWindow });
        spawn(entry, anotherWindow, reply, later);
    }, value => { result = value; }, currentContent, contentOnly);
    for (let i = 0; !result && jobs.length && i < 300; ++i) {
        jobs.sort((a, b) => a.at - b.at);
        const next = jobs.shift();
        now = next.at;
        next.callback();
    }
    assert.ok(result, "restore must finish");
    return { result, requests };
}

test("starts closed applications and places new window IDs after reboot", () => {
    const api = script();
    const old = browser("previous-session", "Document – Kate", left, rect(-1520, 90, 600, 510));
    old.desktopFileName = "org.kde.Kate";
    const saved = api.captureLayout(workspace([old], [left, right]));
    const fresh = browser("next-session", "Kate", right, rect(60, 40, 500, 370));
    fresh.desktopFileName = "org.kde.Kate";
    const windows = [];

    const { result, requests } = reopen(api, workspace(windows, [left, right]), saved, (_entry, _another, reply, later) => {
        reply({ started: true, aliases: [] });
        later(900, () => windows.push(fresh));
    });

    assert.deepEqual(requests, [{ app: "org.kde.kate", desktopId: "org.kde.Kate.desktop", anotherWindow: false }]);
    assert.equal(result.restored, 1);
    assert.equal(fresh.output, left);
    assert.equal(JSON.stringify(fresh.frameGeometry), JSON.stringify(old.frameGeometry));
});

test("waits for session-restored windows and opens only genuinely missing extra windows", () => {
    const api = script();
    const saved = api.captureLayout(workspace([
        browser("old-a", "A", left, rect(-1500, 70, 520, 500)),
        browser("old-b", "B", right, rect(245, 115, 810, 490)),
    ], [left, right]));

    for (const opensBoth of [true, false]) {
        const fresh = [
            browser("new-b", "B", left, rect(-1300, 220, 400, 350)),
            browser("new-a", "A", right, rect(0, 250, 450, 290)),
        ];
        const windows = [];
        const { result, requests } = reopen(api, workspace(windows, [left, right]), saved, (_entry, another, reply, later) => {
            reply({ started: true, aliases: [] });
            if (another) {
                later(250, () => windows.push(fresh[1]));
            } else {
                later(500, () => windows.push(fresh[0]));
                if (opensBoth) later(850, () => windows.push(fresh[1]));
            }
        });
        assert.deepEqual(requests.map(request => request.anotherWindow), opensBoth ? [false] : [false, true]);
        assert.equal(result.restored, 2);
        assert.equal(fresh[0].output, right);
        assert.equal(fresh[1].output, left);
    }
});

test("skips disconnected outputs and never relaunches an already open matching application", () => {
    const api = script();
    const existing = browser("still-open", "Docs", right, rect(70, 120, 600, 420));
    const offline = browser("closed", "Other", left, rect(-1350, 75, 500, 520));
    offline.desktopFileName = "another.application";
    const saved = api.captureLayout(workspace([existing, offline], [left, right]));
    const { result, requests } = reopen(api, workspace([existing], [right]), saved, () => {
        assert.fail("No new process is needed");
    });
    assert.equal(result.restored, 1);
    assert.equal(result.missingOutput, 1);
    assert.deepEqual(requests, []);
});

test("older profiles try the saved app key and time out without launching the app again", () => {
    const api = script();
    const old = browser("older-id", "Docs", right, rect(115, 45, 620, 410));
    const saved = api.captureLayout(workspace([old], [right]));
    delete saved[0].desktopId;
    const { result, requests } = reopen(api, workspace([], [right]), saved, (_entry, _another, reply) => {
        reply({ started: true, aliases: [] });
    });
    assert.equal(result.restored, 0);
    assert.equal(result.notOpened, 1);
    assert.deepEqual(requests, [{ app: "org.browser", desktopId: undefined, anotherWindow: false }]);
});

test("matching browser contents reuse the window and changed contents open a separate one", () => {
    const api = script();
    const window = browser("open-id", "Site", left, rect(-1500, 80, 660, 620));
    const saved = api.captureLayout(workspace([window], [left, right]));
    saved[0].content = { kind: "chrome", items: ["https://current.example/"], profile: "Default" };
    const windows = [window];
    const reuse = reopen(api, workspace(windows, [left, right]), saved, () => {
        assert.fail("Same content must not open a duplicate");
    }, [{ id: window.internalId, content: saved[0].content }]);
    assert.equal(reuse.result.restored, 1);
    assert.deepEqual(reuse.requests, []);

    window.frameGeometry = rect(-1400, 200, 500, 450);
    const unchanged = window.frameGeometry;
    const newWindow = browser("new-id", "Current", right, rect(100, 120, 500, 350));
    const result = reopen(api, workspace(windows, [left, right]), saved, (entry, another, reply, later) => {
        assert.equal(entry.content.items[0], "https://current.example/");
        assert.equal(another, true);
        reply({ started: true });
        later(400, () => windows.push(newWindow));
    }, [{ id: window.internalId, content: { kind: "chrome", items: ["https://other.example/"], profile: "Default" } }]);
    assert.equal(result.result.restored, 1);
    assert.equal(newWindow.output, left);
    assert.equal(newWindow.frameGeometry.x, -1500);
    assert.equal(window.frameGeometry, unchanged);
});


test("profile preview distinguishes reused, missing and untouched windows without changing them", () => {
    const api = script();
    const open = browser("open", "Open", left, rect(-1450, 50, 600, 400));
    const other = { ...open, internalId: "other", desktopFileName: "org.other", caption: "Other" };
    const missing = { ...open, internalId: "missing", desktopFileName: "org.missing", caption: "Missing" };
    const unplugged = { ...open, internalId: "right", output: right, caption: "Unplugged" };
    const saved = api.captureLayout(workspace([open, missing, unplugged], [left, right]));
    const initial = open.frameGeometry;
    const outcome = api.previewProfile(workspace([open, other], [left]), saved);
    assert.equal(open.frameGeometry, initial);
    assert.equal(outcome.move, 1);
    assert.equal(outcome.launch, 1);
    assert.equal(outcome.missingOutput, 1);
    assert.equal(outcome.ignored, 1);
    assert.equal(JSON.stringify(outcome.report.map(row => row.status)), '["move","launch","missingOutput","ignored"]');
});


test("single-screen adaptation maps each source monitor to an existing desktop", () => {
    const api = script();
    const first = { id: "one", name: "One" };
    const second = { id: "two", name: "Two" };
    const l = browser("left", "Left", left, rect(-1450, 50, 600, 400));
    const r = browser("right", "Right", right, rect(50, 50, 600, 400));
    const saved = api.captureLayout(workspace([l, r], [left, right]));
    const single = { ...workspace([l, r], [right]), desktops: [first, second], currentDesktop: first };
    const plan = api.adaptSingleScreen(single, saved);
    assert.equal(JSON.stringify(plan.map(entry => [entry.output.name, entry.desktopIds[0]])), '[["DP-2","two"],["DP-2","one"]]');
    assert.equal(saved[0].output.name, "DP-1");
    assert.equal(api.adaptSingleScreen({ ...single, desktops: [first] }, saved), saved);
});


test("browser-only restore opens saved content without enforcing monitor or moving windows", () => {
    const api = script();
    const savedWindow = browser("saved", "Browser", left, rect(-1450, 50, 600, 400));
    const saved = api.captureLayout(workspace([savedWindow], [left]));
    saved[0].content = {kind: "chrome", items: ["https://example.test/"]};
    const fresh = browser("fresh", "Browser", right, rect(60, 80, 500, 310));
    const originalFrame = fresh.frameGeometry;
    const live = [];
    const outcome = reopen(api, workspace(live, [right]), saved, (entry, anotherWindow, reply, later) => {
        assert.equal(entry.content.items[0], "https://example.test/");
        reply({started: true});
        later(400, () => live.push(fresh));
    }, [], true);
    assert.equal(outcome.result.ready, 1);
    assert.equal(outcome.result.restored, 0);
    assert.equal(outcome.result.missingOutput, 0);
    assert.equal(fresh.frameGeometry, originalFrame);
});

test("quick window actions place a window on a half, output, or virtual desktop", () => {
    const api = script();
    const win = browser("move", "Move", right, rect(50, 50, 300, 300));
    const one = { id: "work" }, two = { id: "test" };
    const space = { ...workspace([win], [left, right]), desktops: [one, two], currentDesktop: one };
    assert.equal(api.navigateWorkspace(space, "move-window", "move", right,
        { kind: "half", destination: "right" }).success, true);
    assert.equal(win.frameGeometry.x, 960);
    assert.equal(win.frameGeometry.width, 960);
    const sizes = [];
    Object.assign(win, { maximizable: true, minimized: true, setMaximize: (vertical, horizontal) => sizes.push([vertical, horizontal]) });
    assert.equal(api.navigateWorkspace(space, "move-window", "move", right,
        { kind: "full", destination: "full" }).success, true);
    assert.deepEqual(sizes, [[true, true]]);
    assert.equal(win.minimized, false);
    assert.equal(api.navigateWorkspace(space, "move-window", "move", right,
        { kind: "output", destination: left.name }).success, true);
    assert.equal(win.output, left);
    assert.equal(api.navigateWorkspace(space, "move-window", "move", right,
        { kind: "desktop", destination: two.id }).success, true);
    assert.equal(win.desktops[0], two);
});

test("window group raises only when every member is visible on its current desktop", () => {
    const api = script();
    const one = { id: "work" }, two = { id: "test" };
    const a = browser("a", "A", right, rect(50, 50, 300, 300));
    const b = browser("b", "B", right, rect(250, 50, 300, 300));
    a.minimized = b.minimized = true;
    b.desktops = [two];
    const space = { ...workspace([a, b], [right]), desktops: [one, two], currentDesktop: one };
    assert.equal(api.navigateWorkspace(space, "focus-window-group", "", right, { group: ["a", "b"] }).success, false);
    assert.equal(a.minimized, true);
    b.desktops = [one];
    assert.equal(api.navigateWorkspace(space, "focus-window-group", "", right, { group: ["a", "b"] }).success, true);
    assert.equal(a.minimized, false);
    assert.equal(b.minimized, false);
    assert.equal(space.activeWindow, b);
});


test("window retry uses only the failed live identity and excludes browser content", () => {
    const api = script();
    const original = browser("saved", "Exact title", right, rect(50, 50, 600, 400));
    const saved = api.captureLayout(workspace([original], [right]));
    saved[0].content = { kind: "chrome", items: ["https://private.example/"] };
    const failed = browser("actual", "Exact title", right, rect(250, 50, 600, 400));
    failed.moveable = false;
    const space = workspace([failed], [right]);
    let result;
    const immediate = (_, fn) => fn();
    api.restoreLayout(space, saved, immediate, value => { result = value; });
    assert.equal(result.report[0].retry.id, "actual");
    assert.equal(result.report[0].retry.content, undefined);
    const replacement = browser("replacement", "Exact title", right, rect(350, 50, 600, 400));
    api.retrySameWindows(workspace([replacement], [right]), [result.report[0].retry],
        immediate, value => { assert.equal(value.unmatched, 1); });
    assert.equal(replacement.frameGeometry.x, 350);
    failed.moveable = true;
    api.retrySameWindows(space, [result.report[0].retry], immediate,
        value => { assert.equal(value.restored, 1); });
    assert.equal(failed.frameGeometry.x, 50);
});


test("automatic geometry adaptation clamps saved out-of-bounds frames and skips other identities", () => {
    const api = script();
    const next = monitor("eDP-1", "laptop", rect(0, 0, 1600, 900));
    const first = { id: "first" }, second = { id: "second" };
    const savedLeft = browser("exact", "Exact", left, rect(-1700, -100, 650, 350));
    const savedRight = browser("gone", "Replacement", right, rect(20, 45, 500, 400));
    const saved = api.captureLayout(workspace([savedLeft, savedRight], [left, right]));
    const exact = browser("exact", "Exact", next, rect(200, 200, 400, 350));
    const replacement = browser("different", "Replacement", next, rect(250, 250, 400, 350));
    const space = { ...workspace([exact, replacement], [next]), desktops: [first, second], currentDesktop: first };
    const adapted = api.adaptSingleScreen(space, saved);
    api.retrySameWindows(space, adapted, (_, fn) => fn(), outcome => {
        assert.equal(outcome.restored, 1);
        assert.equal(outcome.unmatched, 1);
    });
    assert.equal(exact.frameGeometry.x, 0);
    assert.equal(exact.frameGeometry.y, 0);
    assert.equal(replacement.frameGeometry.x, 250);
});


test("portable mapping validates targets and preview has no side effects; apply only moves preview identities", () => {
    const api = script();
    const old = monitor("Old-DP", "old", rect(0, 0, 1600, 900));
    const saved = api.captureLayout(workspace([browser("old", "Example", old, rect(-60, 70, 500, 400))], [old]));
    const matching = browser("live", "Example", left, rect(-1500, 120, 500, 400));
    const replacement = browser("replacement", "Example", left, rect(-1350, 120, 500, 400));
    const space = workspace([matching], [left, right]);
    const immediate = (_, fn) => fn();
    let result;
    const done = value => { result = value; };
    for (const bad of [{}, { "Old-DP": "missing" }, { "other": right.name }, { "Old-DP": 3 }]) {
        api.mappedGeometry(space, saved, bad, true, immediate, done);
        assert.equal(result.invalidMapping, true);
    }
    const map = { "Old-DP": right.name };
    api.mappedGeometry(space, saved, map, true, immediate, done);
    assert.equal(result.report[0].status, "move");
    assert.equal(result.report[0].output, right.name);
    assert.equal(matching.output, left);
    const plan = result.mappedPlan;
    api.mappedGeometry(workspace([replacement], [left, right]), saved, map, false, immediate, done, plan);
    assert.equal(result.unmatched, 1);
    assert.equal(replacement.output, left);
    api.mappedGeometry(space, saved, map, false, immediate, done, plan);
    assert.equal(result.restored, 1);
    assert.equal(matching.output, right);
    assert.equal(matching.frameGeometry.x, 0);
});

test("portable mapping requires a fresh preview after output mode or work area changes", () => {
    const api = script();
    const source = monitor("saved", "source", rect(0, 0, 1600, 900));
    const saved = api.captureLayout(workspace([browser("saved-window", "Docs", source, rect(160, 90, 800, 450))], [source]));
    const win = browser("live", "Docs", left, rect(-1480, 120, 400, 300));
    const original = win.frameGeometry;
    const target = { ...right, scale: 1 };
    let area = rect(0, 20, 1920, 1060);
    const space = { ...workspace([win], [left, target]), clientArea: (_, output) => output === target ? area : output.geometry };
    const map = { saved: target.name };
    let result;
    const run = (preview, plan) => {
        api.mappedGeometry(space, saved, map, preview, (_, fn) => fn(), value => { result = value; }, plan);
        return result;
    };
    const previewPlan = () => {
        const preview = run(true);
        return preview.mappedPlan;
    };
    const originalPlan = previewPlan();
    target.scale = 1.25;
    target.geometry = rect(200, 80, 1536, 864);
    area = rect(200, 100, 1536, 820);
    assert.equal(run(false, originalPlan).invalidMapping, true);
    assert.equal(win.output, left);
    assert.equal(win.frameGeometry, original);

    const resizedPlan = previewPlan();
    area = rect(200, 130, 1536, 800);
    assert.equal(run(false, resizedPlan).invalidMapping, true);
    assert.equal(win.output, left);
    assert.equal(win.frameGeometry, original);

    assert.equal(run(false, previewPlan()).restored, 1);
    assert.equal(win.output, target);
    assert.equal(JSON.stringify(win.frameGeometry), JSON.stringify(rect(354, 210, 768, 400)));
});

test("standard apply rejects a closed or replaced window before moving or launching anything", () => {
    const api = script();
    const original = browser("original", "Editor", left, rect(-1550, 50, 500, 400));
    const saved = api.captureLayout(workspace([original], [left]));
    const plan = api.previewProfile(workspace([original], [left]), saved).plan;
    const replacement = browser("replacement", "Editor", left, rect(-1450, 130, 500, 400));
    const before = replacement.frameGeometry;
    let result;
    for (const windows of [[], [replacement]]) {
        api.restoreProfile(workspace(windows, [left]), saved, (_, fn) => fn(), () => {
            assert.fail("stale preview must never launch an application");
        }, value => { result = value; }, undefined, false, plan);
        assert.equal(result.stalePreview, true);
        assert.equal(replacement.frameGeometry, before);
    }
});

test("preview drag clamps to a target screen with a negative origin", () => {
    const api = script()
    const win = browser("move", "Preview", right, rect(0, 0, 400, 200))
    const space = workspace([win], [left, right])
    const drop = destination => api.navigateWorkspace(space, "move-window", "move", right, {kind:"point", destination}).success
    assert.equal(drop("bad"), false)
    assert.equal(drop("-1800,0"), false)
    assert.equal(drop("-1590,890"), true)
    assert.equal(win.output, left)
    assert.deepEqual({...win.frameGeometry}, rect(-1600,700,400,200))
})

// Resume deliberately differs from ordinary restore: it must never guess
// an application-only match or reopen content after a login.
test("resume offers only exact live identities and preserves every other window and desktop", () => {
    const api = script();
    const desk = { id: "work" };
    const old = browser("old", "Editor — notes", left, rect(-1500, 20, 800, 600));
    const ambiguous = browser("old-two", "Same title", left, rect(-650, 20, 600, 500));
    const absent = browser("old-three", "Different document", right, rect(20, 20, 800, 600));
    const saved = api.captureLayout(workspace([old, ambiguous, absent], [left, right]));
    const matched = { ...browser("new", old.caption, right, rect(100, 100, 300, 200)), desktops: [desk] };
    const a = browser("a", ambiguous.caption, right, rect(200, 200, 200, 200));
    const b = browser("b", ambiguous.caption, right, rect(300, 300, 200, 200));
    const unrelated = browser("unrelated", "Unrelated", right, rect(400, 400, 200, 200));
    const full = { ...browser("full", absent.caption, right, rect(0, 0, 1920, 1080)), fullScreen: true };
    const foreign = { ...browser("foreign", absent.caption, right, rect(20, 20, 200, 200)), activities: ["other"] };
    const space = { ...workspace([matched, a, b, unrelated, full, foreign], [left, right]), desktops: [desk], currentActivity: "current" };
    const snapshots = [matched, a, b, unrelated, full, foreign].map(w => JSON.stringify(w.frameGeometry));
    const run = (preview, plan) => { let result; api.resumeGeometry(space, saved, preview, (_, fn) => fn(), value => { result = value; }, plan); return result; };
    const preview = run(true);
    assert.equal(preview.move, 1); assert.equal(preview.unmatched, 2);
    assert.deepEqual([matched, a, b, unrelated, full, foreign].map(w => JSON.stringify(w.frameGeometry)), snapshots);
    const applied = run(false, preview.plan);
    assert.equal(applied.restored, 1);
    assert.equal(applied.before.length, 1, "undo must not include unrelated windows");
    assert.equal(applied.before[0].id, "new");
    assert.equal(matched.output, left);
    assert.equal(JSON.stringify(matched.frameGeometry), JSON.stringify(old.frameGeometry));
    assert.equal(matched.desktops[0], desk);
    assert.deepEqual([a, b, unrelated, full, foreign].map(w => JSON.stringify(w.frameGeometry)), snapshots.slice(1));
    assert.equal(full.fullScreen, true);
});

test("resume invalidates stale preview on changed frame, identity or monitor work area; no geometry changes", () => {
    const api = script();
    const original = browser("original", "Editor", left, rect(-1500, 20, 800, 600));
    const saved = api.captureLayout(workspace([original], [left, right]));
    const live = browser("new", "Editor", right, rect(100, 100, 300, 200));
    const windows = [live];
    let areaShift = 0;
    const space = { ...workspace(windows,[left,right]), clientArea: (_area, output) => ({...output.geometry, y: output.geometry.y + areaShift, height: output.geometry.height - areaShift}) };
    const run = (preview, plan) => { let result; api.resumeGeometry(space, saved, preview, (_, fn) => fn(), value => { result = value; }, plan); return result; };
    let preview = run(true);
    live.frameGeometry = rect(350, 100, 300, 200);
    assert.equal(run(false, preview.plan).stalePreview, true);
    assert.equal(live.output, right); assert.equal(live.frameGeometry.x, 350);
    preview = run(true);
    windows[0] = browser("replacement", "Editor", right, rect(100, 100, 300, 200));
    assert.equal(run(false, preview.plan).stalePreview, true);
    assert.equal(windows[0].output, right);
    preview = run(true); areaShift = 30;
    assert.equal(run(false, preview.plan).stalePreview, true);
    assert.equal(windows[0].output, right);
});

const tileFixture = () => {
    const desk = {id:"current"}, otherDesk = {id:"other"};
    const win = (id, output = left, desktop = desk) => ({...browser(id,id,output,rect(output.geometry.x + 20, 40, 420, 360)),desktops:[desktop],activities:["active"]});
    const first = win("a"), second = win("b"), third = win("c"), fourth = win("d");
    const unrelated = [win("unselected"), {...win("minimized"),minimized:true}, {...win("fullscreen"),fullScreen:true},
        win("another-screen",right), win("another-desktop",left,otherDesk), {...win("another-activity"),activities:["other"]},
        {...win("hidden"),hidden:true}, {...win("fixed"),resizeable:false}, {...win("already-maximized"),maximizeMode:3},
        {...win("native-tile"),tile:{id:"native"}}];
    const windows = [first,second,third,fourth,...unrelated];
    const space = {...workspace(windows,[left,right]),desktops:[desk,otherDesk],currentDesktop:desk,currentActivity:"active"};
    return {first,second,third,fourth,unrelated,windows,space,desk,otherDesk};
};

test("tile preview/apply uses exact selected ids on the current output and offers guarded undo", () => {
    const api = script(), {first,second,third,fourth,unrelated,space,desk} = tileFixture();
    const chosen = [second,first,third,fourth];
    const original = chosen.map(w => JSON.stringify(w.frameGeometry)), other = unrelated.map(w => JSON.stringify(w.frameGeometry));
    const request = { ids: chosen.map(w=>w.internalId), output: "DP-1", preset: "grid", gap: 8 };
    const run = (preview, plan) => { let result; api.tileGeometry(space,request,preview,(_,fn)=>fn(),value=>{result=value},plan);return result; };
    const plan = run(true);
    assert.equal(plan.success,true); assert.equal(plan.rows.length,4);
    assert.equal(plan.rows[0].id,"b","selection order determines slots");
    assert.deepEqual(chosen.map(w=>JSON.stringify(w.frameGeometry)),original);
    const done = run(false,plan.plan);
    assert.equal(done.placed,4); assert.equal(done.success,true); assert.ok(done.undoPlan);
    assert.deepEqual(JSON.parse(JSON.stringify(second.frameGeometry)),{x:-1592,y:8,width:788,height:438});
    assert.deepEqual(JSON.parse(JSON.stringify(fourth.frameGeometry)),{x:-796,y:454,width:788,height:438});
    assert.deepEqual(unrelated.map(w=>JSON.stringify(w.frameGeometry)),other);
    assert.ok(chosen.every(w=>w.output===left && w.desktops[0]===desk));
    let undone; api.undoTileGeometry(space,done.undoPlan,(_,fn)=>fn(),value=>{undone=value});
    assert.equal(undone.success,true);
    assert.deepEqual(chosen.map(w=>JSON.stringify(w.frameGeometry)),original);
    assert.deepEqual(unrelated.map(w=>JSON.stringify(w.frameGeometry)),other);
});

test("tile rejects all of a selection if any id is hidden, ambiguous, not movable, or on another output/workspace", () => {
    const api = script(), {first,space,unrelated,windows} = tileFixture();
    const run = ids => {let result;api.tileGeometry(space,{ids,output:"DP-1",preset:"halves",gap:0},true,(_,fn)=>fn(),x=>{result=x});return result;};
    for(const window of unrelated.filter(w=>w.internalId!=="unselected")) assert.equal(run(["a",window.internalId]).success,false,window.internalId);
    assert.equal(run(["a","a"]).success,false);
    windows.push({...first}); assert.equal(run(["a","b"]).success,false,"duplicate live id is ambiguous");
    assert.equal(first.frameGeometry.width,420);
});

test("tile stale preview and stale undo fail closed if identity, geometry, visibility, desktop or work area changed", () => {
    const api=script(), {first,second,space,desk,otherDesk}=tileFixture();
    const request={ids:["a","b"],output:"DP-1",preset:"halves",gap:8};
    const run=(preview,plan)=>{let result;api.tileGeometry(space,request,preview,(_,fn)=>fn(),value=>{result=value},plan);return result;};
    let preview=run(true); second.minimized=true;
    assert.equal(run(false,preview.plan).stalePreview,true); assert.equal(first.frameGeometry.width,420);
    second.minimized=false; preview=run(true); second.caption="Different";
    assert.equal(run(false,preview.plan).stalePreview,true); assert.equal(first.frameGeometry.width,420);
    preview=run(true); space.currentDesktop=otherDesk;
    assert.equal(run(false,preview.plan).stalePreview,true); assert.equal(first.frameGeometry.width,420);
    space.currentDesktop=desk; preview=run(true); space.clientArea=(_a,output)=>({...output.geometry,height:output.geometry.height-30});
    assert.equal(run(false,preview.plan).stalePreview,true); assert.equal(first.frameGeometry.width,420);
    const done=run(false,run(true).plan); assert.equal(done.success,true);
    const firstAfter=JSON.stringify(first.frameGeometry); second.frameGeometry=rect(-800,20,300,300);
    let result; api.undoTileGeometry(space,done.undoPlan,(_,fn)=>fn(),value=>{result=value});
    assert.equal(result.stalePreview,true); assert.equal(JSON.stringify(first.frameGeometry),firstAfter);
});

test("all six tiling presets produce non-overlapping cells inside the work area with the chosen gap", () => {
    const api = script(), {space} = tileFixture();
    const options = [["halves",2],["stacked",2],["wide",2],["thirds",3],["main",3],["grid",4]];
    for (const [preset,count] of options) {
        let result; api.tileGeometry(space,{ids:["a","b","c","d"].slice(0,count),output:"DP-1",preset,gap:8},true,(_,fn)=>fn(),value=>{result=value});
        assert.equal(result.success,true,preset);
        const targets=result.plan.rows.map(row=>row.target);
        for (const [x,y,w,h] of targets) assert.ok(x>=-1592 && y>=8 && x+w<=-8 && y+h<=892,preset);
        for (let i=0;i<targets.length;i++) for(let j=i+1;j<targets.length;j++) {
            const [x,y,w,h]=targets[i], [X,Y,W,H]=targets[j];
            assert.ok(x+w+8<=X || X+W+8<=x || y+h+8<=Y || Y+H+8<=y,preset);
        }
    }
});
