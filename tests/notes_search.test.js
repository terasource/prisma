const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const source = fs.readFileSync(path.resolve(__dirname, "../ui/NotesSearch.js"), "utf8").replace(".pragma library", "")
const { filter, tagsFor, parseTags, allTags, projectScope, verifiedProjectPath, projectKeyFor } = Function(source + "\nreturn { filter, tagsFor, parseTags, allTags, projectScope, verifiedProjectPath, projectKeyFor }")()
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

test("current path must exactly match an explicitly linked single active profile", () => {
    const folder = "/fixture/projects/app"
    const profile = {id:"work",projects:[folder]}
    assert.equal(verifiedProjectPath({path:folder}, [profile], "work"),folder)
    assert.equal(verifiedProjectPath({path:folder+"/src"}, [profile], "work"),"")
    assert.equal(verifiedProjectPath({path:folder+"-extra"}, [profile], "work"),"")
    assert.equal(verifiedProjectPath({path:folder}, [profile], "different"),"")
    assert.equal(verifiedProjectPath({path:folder}, [profile,profile], "work"),"")
    assert.equal(verifiedProjectPath({path:folder}, [{id:"work",projects:[folder,"/another/app"]}], "work"),"",
        "identical display names are ambiguous without exposing paths")
    assert.equal(verifiedProjectPath({path:folder}, [{id:"work",projects:[folder,folder]}], "work"),"")
    assert.equal(verifiedProjectPath({path:"relative"}, [{id:"work",projects:["relative"]}], "work"),"")
    assert.equal(verifiedProjectPath({}, [profile], "work"),"")
})
test("project scope matches only an exact opaque key and composes with other filters", () => {
    const a="a".repeat(64), b="b".repeat(64)
    const mixed=[rows[0], {...rows[1], projectKey:a}, {...rows[2], projectKey:b},
        {id:"malformed",text:"İş",projectKey:a+"\n"}]
    assert.deepEqual(projectScope(mixed,"").map(row=>row.id),["old","project","other","malformed"])
    assert.deepEqual(projectScope(mixed,a).map(row=>row.id),["project"])
    assert.deepEqual(filter(projectScope(mixed,a),"iş","Sprint 2").map(row=>row.id),["project"])
    assert.deepEqual(projectScope(mixed,a.slice(0,63)),[])
    assert.equal(projectKeyFor(mixed[3]),"")
    assert.equal(projectKeyFor(mixed[0]),"")
})
