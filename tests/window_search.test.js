const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const qml = fs.readFileSync(path.resolve(__dirname, "../ui/WindowsPane.qml"), "utf8");
const getFunction = name => { const start = qml.indexOf("    function " + name + "("); return qml.slice(start, qml.indexOf("\n    }", start) + 6); };
const source = ["normalized", "filterWindows"].map(name => getFunction(name)).join("\n");
const filter = Function(source + "\nreturn filterWindows;")();
const windows = [
    { id: 1, title: "Çizim: pencere", app: "krita", desktop: "Çalışma Alanı", output: "DP-1" },
    { id: 2, title: "Main.cpp", app: "kate", desktop: "Çalışma Alanı", output: "HDMI-1" },
    { id: 3, title: "Staging server", app: "konsole", desktop: "Sistem", output: "DP-1" },
];
const lookup = window => ({ name: { krita: "Krita", kate: "Kate", konsole: "Terminal" }[window.app] });
const ids = query => filter(windows, query, lookup).map(window => window.id);

assert.deepEqual(ids(""), [1, 2, 3]);
assert.deepEqual(ids("kate calisma"), [2]);
assert.deepEqual(ids("app:terminal desktop:sistem"), [3]);
assert.deepEqual(ids('masaüstü:"Çalışma Alanı" ekran:DP-1'), [1]);
assert.deepEqual(ids('başlık:"çizim: pencere"'), [1]);
assert.deepEqual(ids("desktop:kate"), []);

const groupToggle = Function(getFunction("groupToggle") + "\nreturn groupToggle;")();
assert.deepEqual(groupToggle(["a", "b"], "b"), ["a"]);
assert.deepEqual(groupToggle(["a"], "b"), ["a", "b"]);
const full = ["a", "b", "c", "d", "e", "f", "g", "h"];
assert.deepEqual(groupToggle(full, "i"), full);

const moveTargets = Function(getFunction("moveTargets") + "\nreturn moveTargets;")();
const targets = moveTargets({ output: "DP-1" }, [
    { id: "DP-1", name: "DP-1" }, { id: "USB-1", name: "USB-1" }
], [{ id: "work", name: "Work" }]);
assert.deepEqual(targets.map(({ kind, id }) => [kind, id]), [
    ["output", "USB-1"], ["desktop", "work"], ["half", "left"], ["half", "right"]
]);
