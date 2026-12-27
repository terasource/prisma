const {test}=require('node:test')
const assert=require('node:assert/strict')
const {readFileSync}=require('node:fs')
const {resolve}=require('node:path')
const load=()=>new Function(readFileSync(resolve(__dirname,'../ui/GlowMath.js'),'utf8').replace('.pragma library','')+'\nreturn {layerOpacity,profile}')()
function composite(values){return 1-values.reduce((rest,a)=>rest*(1-a),1)}
test('nested frames reproduce an even monotonic soft falloff independent of layer count',()=>{
    const {layerOpacity,profile}=load()
    for(const layers of [7,11,15,24]){
        const alpha=Array.from({length:layers},(_,i)=>layerOpacity(i,layers,1))
        for(let i=0;i<layers;i++){assert.ok(Math.abs(composite(alpha.slice(i))-profile(i/layers,1))<1e-8);assert.ok(alpha[i]>=0&&alpha[i]<=1)}
        assert.ok(composite(alpha)<.35)
    }
})
test('disabled and extreme glow stay bounded',()=>{
    const {layerOpacity,profile}=load();assert.equal(layerOpacity(0,15,0),0);assert.equal(layerOpacity(0,0,1),0);assert.equal(layerOpacity(0,15,NaN),0)
    assert.equal(profile(1,1),0);assert.ok(profile(0,100)<=.5)
    assert.ok(profile(.5,1)<profile(0,1));assert.ok(profile(0,2)>profile(0,1))
})
