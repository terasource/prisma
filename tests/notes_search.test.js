const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const source = fs.readFileSync(path.resolve(__dirname, "../ui/NotesSearch.js"), "utf8").replace(".pragma library", "")
const { filter, tagsFor, parseTags, allTags } = Function(source + "\nreturn { filter, tagsFor, parseTags, allTags }")()
const rows = [
    {id:"old", text:"Süt ve kahve", pinned:true},
    {id:"project", text:"İş dosyası", tags:["Sprint 2","Araştırma"]},
    {id:"other", text:"Kahve makinesi", tags:["sprint 2"]}
]
test("search keeps the original note order and matches Turkish text plus tag tokens", () => {
    assert.deepEqual(filter(rows, "", "").map(row => row.id), ["old", "project", "other"])
    assert.deepEqual(filter(rows, "sut KAHVE", "").map(row => row.id), ["old"])
    assert.deepEqual(filter(rows, "is arastirma", "").map(row => row.id), ["project"])
    assert.deepEqual(filter(rows, "", "sprint 2").map(row => row.id), ["project", "other"])
    assert.deepEqual(filter(rows, "kahve", "Sprint 2").map(row => row.id), ["other"])
    assert.deepEqual(allTags(rows), ["Araştırma", "Sprint 2"])
})
test("bounded optional tags preserve display spelling, reject bad inputs and handle old notes", () => {
    assert.deepEqual(tagsFor(rows[0]), [])
    assert.deepEqual(tagsFor({tags: "malformed"}), [])
    assert.deepEqual(tagsFor({tags: {length: 1e9}}), [])
    assert.deepEqual(parseTags(" İş, IS, Sprint 2 "), ["İş", "Sprint 2"])
    assert.deepEqual(parseTags(""), [])
    assert.equal(parseTags("x".repeat(25)), null)
    assert.equal(parseTags("one,2,3,4,5,6,7,8,9"), null)
    assert.equal(parseTags("bad\u202etag"), null)
})
