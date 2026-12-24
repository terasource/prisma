const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

// Exercise the production QML JavaScript without needing KWin or a display.
const qml = fs.readFileSync(path.resolve(__dirname, "../ui/BottomDock.qml"), "utf8");
const fn = qml.match(/    function packEntries\(slots\) \{[\s\S]*?\n    \}/)?.[0];
assert(fn, "the dock exposes a packing function");
const pack = Function("pins", "windows", "slots", fn + "\nreturn packEntries(slots);");
const pins = [{ id: "p1" }, { id: "p2" }];
const windows = [{ id: "w1" }, { id: "w2", active: true }, { id: "w3" }];
const ids = entries => Array.from(entries, entry => entry.item.id);

let result = pack(pins, windows, 2);
assert.deepEqual(ids(result.shown), ["p1", "w2"]);
assert.deepEqual(ids(result.hidden), ["p2", "w1", "w3"]);

result = pack(pins, windows, 5);
assert.deepEqual(ids(result.shown), ["p1", "p2", "w1", "w2", "w3"]);
assert.deepEqual(ids(result.hidden), []);

result = pack(pins, windows, 0);
assert.deepEqual(ids(result.shown), []);
assert.deepEqual(ids(result.hidden), ["p1", "p2", "w1", "w2", "w3"]);

result = pack(pins, [{ id: "w1" }], 2);
assert.deepEqual(ids(result.shown), ["p1", "p2"]);
assert.deepEqual(ids(result.hidden), ["w1"]);

const getFunction = name => {
    const start = qml.indexOf("    function " + name + "(");
    assert(start >= 0, name + " exists");
    return qml.slice(start, qml.indexOf("\n    }", start) + 6);
};
const mergePins = Function(getFunction("mergePins") + "\nreturn mergePins;")();
const applications = { p3: { id: "p3", name: "Terminal" } };
const merged = mergePins(pins, ["p2", "missing", "p3", "p3"], id => applications[id]);
assert.deepEqual(Array.from(merged, item => item.id), ["p1", "p2", "p3"]);
assert.deepEqual(Array.from(pins, item => item.id), ["p1", "p2"]);

const entryName = Function("inPresentation", "desktop", "Qt", "entry",
    getFunction("entryName") + "\nreturn entryName(entry);");
const browser = { kind: "window", item: { title: "private tab", app: "browser" } };
const fakeDesktop = { windowApp: () => ({ name: "Browser" }) };
assert.equal(entryName(true, fakeDesktop, { uiLanguage: "en" }, browser), "Browser");
assert.equal(entryName(false, fakeDesktop, { uiLanguage: "en" }, browser), "private tab");
