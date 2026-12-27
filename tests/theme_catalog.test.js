const {readFileSync,readdirSync}=require('node:fs')
const {resolve}=require('node:path')
const {test}=require('node:test')
const assert=require('node:assert/strict')
const root=resolve(__dirname,'..')
const Packs=new Function(readFileSync(resolve(root,'ui/ThemePacks.js'),'utf8').replace('.pragma library','')+'\nreturn {valid,parse,encode,maxCode}')()
const {manifest,checked,maximum}=new Function(readFileSync(resolve(root,'ui/ThemeCatalog.js'),'utf8').replace('.pragma library','')+'\nreturn {manifest,checked,maximum}')()
const copy=value=>JSON.parse(JSON.stringify(value))

test('versioned static catalog exactly matches owned local example files and validates every pack',()=>{
    const rows=checked(manifest,Packs.valid)
    const expected=readdirSync(resolve(root,'examples/themes')).filter(f=>/\.(prizmatheme|json)$/i.test(f)).sort()
        .map(f=>Packs.parse(readFileSync(resolve(root,'examples/themes',f),'utf8')))
    assert.equal(manifest.format,'prizma-theme-catalog')
    assert.equal(manifest.version,1)
    assert.ok(rows.length >= 3 && rows.length <= maximum)
    assert.ok(expected.every(Boolean))
    assert.deepEqual(rows.map(p=>p.theme.id).sort(),expected.map(p=>p.theme.id).sort())
    for(const row of rows){
        assert.deepEqual(row,expected.find(p=>p.theme.id===row.theme.id))
        assert.deepEqual(Packs.parse(Packs.encode(row)),row)
        assert.notEqual(row.author,'')
        assert.notEqual(row.license,'')
    }
    const boreal=rows.find(p=>p.theme.id==='community.boreal')
    assert.equal(boreal.author,'Example author')
    assert.equal(boreal.license,'MIT')
})

test('catalog invalid manifest, duplicate id, unsupported pack or metadata fail closed',()=>{
    for(const change of [m=>m.version=2,m=>m.format='web',m=>m.url='https://invalid.example',m=>m.packs.push(m.packs[0]),
        m=>m.packs[0].theme.script='bad()',m=>m.packs[0].author='',m=>m.packs[0].license='',m=>m.packs[0].theme.id='classic',
        m=>m.packs=Array(maximum+1).fill(m.packs[0])]){
        const bad=copy(manifest);change(bad)
        assert.deepEqual(checked(bad,Packs.valid),[])
    }
    assert.deepEqual(checked(manifest,()=>false),[])
    const rows=checked(manifest,Packs.valid);rows[0].theme.name='mutated'
    assert.notEqual(checked(manifest,Packs.valid)[0].theme.name,'mutated','catalog returns independent validated data')
})
