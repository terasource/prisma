const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const source = fs.readFileSync(path.resolve(__dirname, "../ui/DockReadings.js"), "utf8").replace(".pragma library", "")
const { defaultOrder, normalized, moved, offsets, targetAt, groupOrder, moveGroup, groupLanes, groupTargets, statusSpans } = Function(source + "\nreturn {defaultOrder, normalized, moved, offsets, targetAt, groupOrder, moveGroup, groupLanes, groupTargets, statusSpans};")()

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

test("global group order preserves legacy side and rejects incomplete or corrupt overrides", () => {
    assert.deepEqual(groupOrder("", "right"), ["apps","status","tray","clock"])
    assert.deepEqual(groupOrder("apps,apps,status,clock", "left"), ["status","tray","clock","apps"])
    assert.deepEqual(groupOrder("clock,apps,tray,status", "left"), ["clock","apps","tray","status"])
    assert.deepEqual(moveGroup(groupOrder("", "right"),"clock",-1),["apps","status","clock","tray"])
    assert.deepEqual(moveGroup(groupOrder("", "right"),"apps",-1),["apps","status","tray","clock"])
})
test("split lanes reserve both sides; unavailable groups retain logical slots without phantom widths", () => {
    const order = ["clock","apps","tray","status"]
    const lanes = groupLanes(order,{clock:40,tray:30,status:100},3,3,11,8)
    assert.deepEqual(lanes.left.ids,["clock"])
    assert.equal(lanes.left.width,62)
    assert.deepEqual(lanes.right.ids,["tray","status"])
    assert.equal(lanes.right.width,155)
    const targets = groupTargets(lanes,500,3,3,8)
    assert.deepEqual(targets,{clock:3,tray:356,status:389})
    assert.ok(targets.clock+40 < lanes.left.width)
    assert.ok(targets.tray > 500-lanes.right.width)
    const missing=groupLanes(order,{clock:0,tray:0,status:100},3,3,11,8)
    assert.equal(missing.left.width,0)
    assert.equal(missing.right.width,122)
    assert.deepEqual(groupTargets(missing,500,3,3,8),{status:389})
})

test("all 24 group permutations allocate non-overlapping lanes across missing groups", () => {
    function permutations(list) {
        return list.length ? list.flatMap((item,i)=>permutations(list.filter((_,j)=>j!==i)).map(tail=>[item,...tail])) : [[]]
    }
    for (const order of permutations(["apps","status","clock","tray"])) {
        for (const widths of [{status:120,clock:55,tray:48},{status:0,clock:55,tray:0},{status:120,clock:0,tray:48}]) {
            const lanes=groupLanes(order,widths,3,3,11,8), positions=groupTargets(lanes,500,3,3,8)
            assert.ok(lanes.left.width+lanes.right.width < 500)
            for(const id of lanes.left.ids) assert.ok(positions[id]+widths[id] <= lanes.left.width-8)
            for(const id of lanes.right.ids) assert.ok(positions[id] >= 500-lanes.right.width+8)
            for(const lane of [lanes.left,lanes.right]) for(let i=1;i<lane.ids.length;i++)
                assert.ok(positions[lane.ids[i-1]]+widths[lane.ids[i-1]] < positions[lane.ids[i]])
        }
    }
})


test("Refract paints contiguous status groups without covering media or violating a custom order", () => {
    const entries = [
        {id:"memory", x:0, width:56, visible:true},
        {id:"music", x:63, width:120, visible:true},
        {id:"sound", x:190, width:32, visible:true},
        {id:"battery", x:229, width:38, visible:true},
        {id:"weather", x:274, width:42, visible:false}
    ]
    assert.deepEqual(statusSpans(normalized("music"),entries,7), [{x:127,width:140}])
    assert.deepEqual(statusSpans(normalized("memory,music,sound,battery"),entries,7),
        [{x:0,width:56},{x:190,width:77}])
    assert.deepEqual(statusSpans(normalized("music"),entries.filter(row=>row.id === "music"),7),[])
})
