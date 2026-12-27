const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const source = fs.readFileSync(path.resolve(__dirname, "../ui/DockTray.js"), "utf8").replace(".pragma library", "")
const { normalized, pinnable, shown, toggled, search, current, visibility } = Function(source + "\nreturn {normalized, pinnable, shown, toggled, search, current, visibility};")()
const a = {id: ":1.20/StatusNotifierItem", pinKey: "app1"}
const b = {id: ":1.33/StatusNotifierItem", pinKey: "app2"}
test("persistent pin key survives bus registration changes and preserves order", () => {
    const pins = normalized("app2,app1,app1,invalid/path,:1.20")
    assert.deepEqual(pins, ["app2", "app1"])
    assert.deepEqual(shown([a,b], pins, 1), [b])
    const restarted = {...a, id: ":1.99/StatusNotifierItem"}
    assert.deepEqual(shown([restarted,b], pins, 3), [b,restarted])
    assert.deepEqual(shown([restarted,b], pins, 0), [])
    assert.deepEqual(toggled(pins, "app2"), ["app1"])
})
test("ambiguous and transient apps cannot become persistent pins", () => {
    const duplicate = {...a, id: ":1.21/StatusNotifierItem"}
    assert.equal(pinnable([a,duplicate], a), false)
    assert.deepEqual(shown([a,duplicate,b], ["app1","app2"], 3), [b])
    assert.equal(pinnable([a], {id: a.id, pinKey: ""}), false)
})

test("tray search folds names and stable keys, never bus addresses", () => {
    const items = [{...a,name:"İş İzi"},{...b,name:"Browser"}]
    assert.deepEqual(search(items,"is izi"),[items[0]])
    assert.deepEqual(search(items,"APP2"),[items[1]])
    assert.deepEqual(search(items,":1.33"),[])
    assert.equal(current(items,items[1].id),items[1])
    assert.equal(current([items[1],items[1]],items[1].id),null)
    assert.equal(visibility(items[0],["app1"],[items[0]]),"visible")
    assert.equal(visibility(items[0],["app1"],[]),"overflow")
    assert.equal(visibility(items[1],["app1"],[]),"unpinned")
})
