const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const read = name => fs.readFileSync(path.resolve(__dirname, "../ui/" + name), "utf8")
    .replace(".pragma library", "").replace(/^\.import.*$/gm, "")
const Organizer = Function(read("DesktopOrganizer.js") + "\nreturn {localReference};")()
const { normalized, visible, folderLabel, directChild, validRoute, ancestorRoute, viewColumns, reviewRows, visibleReference } = Function("Organizer", read("MiniExplorer.js") + "\nreturn {normalized,visible,folderLabel,directChild,validRoute,ancestorRoute,viewColumns,reviewRows,visibleReference};")(Organizer)
const input = [
    {kind:"file", ref:"file:///fixture/%C4%B0%C5%9F%20notu.pdf", name:"İş notu.pdf", size:1024},
    {kind:"folder", ref:"file:///fixture/Project", name:"Project", size:-1},
    {kind:"file", ref:"file:///fixture/empty.txt", name:"empty.txt", size:0},
    {kind:"file", ref:"file:///fixture/big.png", name:"big.png", size:4096},
    {kind:"file", ref:"https://example.invalid/x.pdf", name:"x.pdf", size:4},
    {kind:"file", ref:"file:///fixture/evil.exe", name:"evil.exe", size:4},
    {kind:"file", ref:"file:///fixture/actual.txt", name:"spoof.txt", size:3}
]
test("normalize only canonical safe immediate references and distinguish empty files from directory size", () => {
    const rows = normalized(input)
    assert.equal(rows.length,4)
    assert.equal(rows.find(r=>r.name==="Project").size,-1)
    assert.equal(rows.find(r=>r.name==="empty.txt").size,0)
    assert.equal(rows.find(r=>r.name==="İş notu.pdf").kind,"file")
    assert.equal(normalized(new Array(121).fill(input[0])).length,0)
    assert.equal(folderLabel("file:///fixture/My%20Folder"),"My Folder")
})
test("name search folds Turkish accents and folders stay grouped for size/name sort", () => {
    const rows = normalized(input)
    assert.deepEqual(visible(rows,"is notu","nameAsc").map(r=>r.name),["İş notu.pdf"])
    assert.deepEqual(visible(rows,"","sizeDesc").map(r=>r.name),["Project","big.png","İş notu.pdf","empty.txt"])
    assert.deepEqual(visible(rows,"","sizeAsc").map(r=>r.name),["Project","empty.txt","İş notu.pdf","big.png"])
    assert.deepEqual(visible(rows,"","nameAsc").map(r=>r.name),["Project","big.png","empty.txt","İş notu.pdf"])
    assert.deepEqual(visible(rows,"pdf","nameAsc").map(r=>r.name),["İş notu.pdf"])
})

test("open affordance is fail closed and only follows explicit backend file eligibility", () => {
    const rows = normalized(input.slice(0,3).map((row,i) => ({...row, openable: i < 2})))
    assert.deepEqual(rows.map(row => row.openable), [true,false,false])
})


test("history scope permits only canonical direct children, not siblings, escaped separators or a different volume", () => {
    const root = "file:///fixture/My%20Folder"
    assert.equal(directChild(root, root + "/Child"), true)
    assert.equal(directChild(root, root + "/doc.pdf", "file"), true)
    assert.equal(directChild("file:///", "file:///home"), true)
    assert.equal(directChild("file:///C:/", "file:///C:/Users"), true)
    for (const candidate of [root, root + "/../other", root + "/Child/Grand", root + "/%2Fetc", root + "/Child/", "file:///fixture/My%20Folder2/x", "file://server/share", "file:///D:/Users", root + "/evil.app"]) {
        assert.equal(directChild(root, candidate), false, candidate)
    }
    assert.equal(directChild("file:///fixture/My Folder", root + "/Child"), false)
})

test("one bounded ancestry route covers Back, current and Forward without another root", () => {
    const root = "file:///root", child = root + "/Child", leaf = child + "/Leaf"
    assert.equal(validRoute(root, [], root, [child, leaf]), true)
    assert.equal(validRoute(root, [root], child, [leaf]), true)
    assert.equal(validRoute(root, [root, child], leaf, []), true)
    assert.equal(validRoute(root, [], child, []), false)
    assert.equal(validRoute(root, [root], child, [root + "/Sibling"]), false)
    assert.equal(validRoute(root, [root], root + "/Elsewhere/Child", []), false)
    assert.equal(validRoute(root, [child], leaf, []), false)
    assert.equal(validRoute(root, null, root, []), false)
    const path = [root]
    for (let i = 0; i < 13; ++i) path.push(path[path.length - 1] + "/" + i)
    assert.equal(validRoute(root, path.slice(0, 12), path[12], []), true)
    assert.equal(validRoute(root, [], root, path.slice(1)), false)
    assert.equal(validRoute(root, path.slice(0, 12), path[12], [path[13]]), false)
})


test("direct ancestor jump preserves the entire visited suffix as Forward and rejects stale routes", () => {
    const root = "file:///root", a = root + "/alpha", b = a + "/beta", c = b + "/gamma", d = c + "/delta"
    const history = [root, a, b], forward = [d]
    assert.deepEqual(ancestorRoute(root, history, c, forward, 0, root),
        {folder:root, history:[], forward:[a, b, c, d]})
    assert.deepEqual(ancestorRoute(root, history, c, forward, 1, a),
        {folder:a, history:[root], forward:[b, c, d]})
    assert.deepEqual(ancestorRoute(root, history, c, forward, 2, b),
        {folder:b, history:[root, a], forward:[c, d]})
    assert.deepEqual(history, [root, a, b])
    assert.deepEqual(forward, [d])
    for (const [index, ref] of [[0, a], [1, root], [3, c], [4, d], [-1, root], [0.5, root], [0, "file:///other"]])
        assert.equal(ancestorRoute(root, history, c, forward, index, ref), null)
    assert.equal(ancestorRoute(root, [root, "file://server/share"], c, forward, 0, root), null)
    assert.equal(ancestorRoute(root, history, c, [root + "/sibling"], 0, root), null)
})


test("one bounded adaptive grid keeps enough space for explicit actions", () => {
    assert.equal(viewColumns("list", 800), 1)
    assert.equal(viewColumns("grid", 123), 1)
    assert.equal(viewColumns("grid", 272), 2)
    assert.equal(viewColumns("grid", 420), 3)
    assert.equal(viewColumns("grid", 10000), 4)
    for (const bad of [NaN, Infinity, -1, 0, null]) assert.equal(viewColumns("grid", bad), 1)
    assert.equal(viewColumns("bad", 800), 1)
})

test("rendered view actions require the exact active review and visible reference", () => {
    const rows = normalized(input)
    const shown = reviewRows(visible(rows, "is notu", "nameAsc"), "review-a")
    assert.equal(shown.length, 1)
    assert.equal(shown[0].review, "review-a")
    assert.equal(visibleReference(shown, "review-a", "review-a", shown[0].ref), shown[0])
    assert.equal(visibleReference(shown, "review-b", "review-a", shown[0].ref), null)
    assert.equal(visibleReference(shown, "review-b", "review-b", shown[0].ref), null)
    assert.equal(visibleReference(shown, "review-a", "review-a", rows[1].ref), null)
    assert.equal(visibleReference(shown, "", "", shown[0].ref), null)
    assert.equal(reviewRows(rows, "").length, 0)
    assert.equal(reviewRows(new Array(121).fill(rows[0]), "review-a").length, 0)
    assert.equal(rows[0].review, undefined)
})
