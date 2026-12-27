const {test}=require('node:test')
const assert=require('node:assert/strict')
const {spawnSync}=require('node:child_process')
const {mkdtempSync,writeFileSync,readFileSync,rmSync}=require('node:fs')
const {tmpdir}=require('node:os')
const {resolve,join}=require('node:path')
const cli=resolve(__dirname,'../scripts/validate-theme-pack.js')
const sample=resolve(__dirname,'../examples/themes/boreal.prizmatheme')
const run=(...args)=>spawnSync(process.execPath,[cli,...args],{encoding:'utf8'})
test('contributor CLI accepts the example, rejects invalid packs without executing content',()=>{
    const good=run(sample);assert.equal(good.status,0,good.stderr);assert.match(good.stdout,/community\.boreal/)
    const dir=mkdtempSync(join(tmpdir(),'prizma-theme-cli-'))
    try {
        const bad=join(dir,'bad.prizmatheme'); const pack=JSON.parse(readFileSync(sample,'utf8'));pack.theme.command='do not execute';writeFileSync(bad,JSON.stringify(pack))
        const invalid=run(bad);assert.notEqual(invalid.status,0);assert.match(invalid.stderr,/invalid|Invalid/)
    } finally {rmSync(dir,{recursive:true,force:true})}
})
test('schema and runtime both require the example visual fields',()=>{
    const schema=JSON.parse(readFileSync(resolve(__dirname,'../docs/prizma-theme.schema.json'),'utf8'))
    const example=JSON.parse(readFileSync(sample,'utf8'))
    assert.deepEqual(schema.required.sort(),Object.keys(example).sort())
    assert.deepEqual(schema.properties.theme.required.sort(),Object.keys(example.theme).sort())
    assert.equal(schema.properties.theme.additionalProperties,false)
})
