const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const source = fs.readFileSync(path.resolve(__dirname, "../ui/DockReadings.js"), "utf8").replace(".pragma library", "")
const { defaultOrder, normalized, moved, offsets, targetAt } = Function(source + "\nreturn {defaultOrder, normalized, moved, offsets, targetAt};")()

test("corrupt and old preferences preserve every known reading exactly once", () => {
    const list = normalized("sound,sound,unknown,music")
    assert.deepEqual(list.slice(0, 2), ["sound", "music"])
    assert.deepEqual([...list].sort(), [...defaultOrder].sort())
    assert.deepEqual(normalized(null), [...defaultOrder])
    assert.deepEqual(normalized(""), [...defaultOrder])
})

test("moving among visible readings leaves hidden entries in their reserved slots", () => {
    const order = normalized("limits,memory,music,sound,battery")
    const changed = moved(order, ["limits", "music", "battery"], "battery", "limits")
    assert.deepEqual(changed.slice(0, 5), ["battery", "memory", "limits", "sound", "music"])
    assert.deepEqual(moved(order, ["limits", "music"], "sound", "music"), order)
    assert.deepEqual(moved(order, ["limits", "music"], "music", "music"), order)
})

test("visual order is packed into the exact original span, including grouped media", () => {
    const entries = [
        { id: "limits", x: 10, width: 46, visible: true },
        { id: "memory", x: 60, width: 30, visible: false },
        { id: "music", x: 60, width: 120, visible: true },
        { id: "sound", x: 184, width: 24, visible: true }
    ]
    const natural = offsets(normalized(""), entries, 4)
    assert.deepEqual(natural, {limits: 0, music: 0, sound: 0})
    const reversed = offsets(normalized("sound,music,limits"), entries, 4)
    assert.deepEqual(reversed, {sound: -174, music: -22, limits: 152})
    assert.equal(10 + reversed.limits + 46, 208)
    assert.equal(targetAt(normalized(""), entries, 4, "sound", -500), "limits")
    assert.equal(targetAt(normalized(""), entries, 4, "sound", -60), "music")
    assert.equal(targetAt(normalized(""), entries, 4, "sound", 0), "sound")
    assert.equal(targetAt(normalized(""), entries, 4, "limits", 1000), "sound")
})
