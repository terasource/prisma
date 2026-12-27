const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const read = name => fs.readFileSync(path.resolve(__dirname, "../ui/" + name), "utf8")
    .replace(".pragma library", "").replace(/^\.import.*$/gm, "")
const Organizer = Function(read("DesktopOrganizer.js") + "\nreturn {localReference};")()
const { normalized, visible, folderLabel } = Function("Organizer", read("MiniExplorer.js") + "\nreturn {normalized,visible,folderLabel};")(Organizer)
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
