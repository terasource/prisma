const {readFileSync}=require('node:fs')
const {resolve}=require('node:path')
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {parse,encode,valid,decodeStore,install,remove,exportCode,metricValue,widgetReading,sampleReading,examples,example,maxCode,maximum}=new Function(
    readFileSync(resolve(__dirname,'../ui/WidgetPacks.js'),'utf8').replace('.pragma library','') +
    '\nreturn {parse,encode,valid,decodeStore,install,remove,exportCode,metricValue,widgetReading,sampleReading,examples,example,maxCode,maximum}')()
const cpu={format:'prizma-widget',version:1,id:'community.widget.cpu-bar',metric:'cpu',style:'bar'}
const json=JSON.stringify(cpu)

test('v1 accepts only the declarative local metric schema and canonical export',()=>{
    assert.equal(valid(cpu),true)
    assert.deepEqual(parse(json),cpu)
    assert.deepEqual(parse(encode(cpu)),cpu)
    assert.equal(encode(cpu),'PrizmaWidget/1 '+json)
    assert.ok(parse(example))
    for (const bad of [
        {...cpu,version:2},{...cpu,format:'prizma-theme'},{...cpu,id:'../cpu'},{...cpu,id:'community.widget.https://evil'},
        {...cpu,id:'community.widget.'},{...cpu,metric:'tokenUsage'},{...cpu,metric:'clipboard'},{...cpu,style:'html'},
        {...cpu,script:'evil()'},{...cpu,url:'https://evil.invalid'},{...cpu,path:'/home/user'},{...cpu,secret:'abc'},
        {...cpu,metric:{source:'cpu'}},{...cpu,style:1}
    ]) assert.equal(parse(JSON.stringify(bad)),null,JSON.stringify(bad))
    assert.equal(parse(json.replace('"metric":"cpu"','"metric":"cpu","metric":"battery"')),null,'duplicate keys rejected')
    assert.equal(parse(json.replace('"metric":"cpu"','"metric":"cpu","\\u006detric":"battery"')),null,'escaped duplicate key rejected')
    assert.equal(parse(' '.repeat(maxCode)+json),null,'whole input bounded')
    assert.equal(encode({...cpu,script:'bad'}),'')
})

test('full store validation fails closed; install, remove and export are explicit and bounded',()=>{
    let raw='[]'
    assert.deepEqual(decodeStore(raw),{ok:true,packs:[]})
    raw=install(raw,json)
    assert.deepEqual(decodeStore(raw).packs,[cpu])
    assert.equal(install(raw,json),null,'same ID cannot overwrite installed pack')
    assert.equal(exportCode(raw,cpu.id),encode(cpu))
    assert.equal(exportCode(raw,'missing'),'')
    assert.equal(remove(raw,'missing'),null)
    for (const bad of ['{broken','{}',JSON.stringify([cpu,cpu]),JSON.stringify([{...cpu,style:'bad'}]),' '.repeat(maximum*maxCode*2+1)]) {
        assert.equal(decodeStore(bad).ok,false)
        assert.equal(install(bad,json),null,'do not repair or overwrite corrupted raw settings silently')
        assert.equal(remove(bad,cpu.id),null)
        assert.equal(exportCode(bad,cpu.id),'')
    }
    for(let i=1;i<maximum;i++) raw=install(raw,JSON.stringify({...cpu,id:'community.widget.test-'+i}))
    assert.equal(decodeStore(raw).packs.length,maximum)
    assert.equal(install(raw,JSON.stringify({...cpu,id:'community.widget.extra'})),null)
    assert.equal(decodeStore(remove(raw,cpu.id)).packs.length,maximum-1)
})

test('only known existing aggregate metric is read; missing and invalid data stay unavailable',()=>{
    const metrics={cpu:17,memory:42,battery:0,secret:'sensitive',path:'/home/user'}
    assert.equal(metricValue(cpu,metrics),17)
    assert.equal(metricValue({...cpu,metric:'memory'},metrics),42)
    assert.equal(metricValue({...cpu,metric:'battery'},metrics),0)
    for(const bad of [-1,101,Infinity,NaN,'44',undefined]) assert.equal(metricValue(cpu,{cpu:bad}),null)
    assert.equal(metricValue({...cpu,metric:'secret'},metrics),null)
    assert.equal(metricValue(cpu,null),null)
    assert.ok(!encode(cpu).includes('17')&&!encode(cpu).includes('sensitive')&&!encode(cpu).includes('/home/user'))
})

test('clock and focus manifests have explicit styles and bounded numeric readings',()=>{
    const clock={...cpu,id:'community.widget.clock',metric:'clock',style:'number'}
    const focus={...cpu,id:'community.widget.focus',metric:'focus',style:'bar'}
    assert.deepEqual(parse(encode(clock)),clock)
    assert.deepEqual(parse(encode(focus)),focus)
    assert.ok(parse(encode({...focus,style:'number'})))
    assert.equal(encode({...clock,style:'bar'}),'')
    assert.equal(parse(JSON.stringify({...focus,project:'secret'})),null)
    assert.deepEqual(sampleReading(clock),{text:'09:41',progress:null})
    assert.deepEqual(sampleReading(focus),{text:'12:30',progress:50})
    const time=new Date(2026,11,27,8,4,22)
    assert.deepEqual(widgetReading(clock,time),{text:'08:04',progress:null})
    assert.equal(widgetReading(clock,new Date(NaN)),null)
    assert.equal(widgetReading(clock,'08:04'),null)
    assert.deepEqual(widgetReading(focus,{active:true,seconds:90,minutes:3}),{text:'01:30',progress:50})
    assert.deepEqual(widgetReading(focus,{active:true,seconds:0,minutes:25}),{text:'00:00',progress:0})
    for(const bad of [{active:false,seconds:1500,minutes:25},{active:true,seconds:-1,minutes:25},
        {active:true,seconds:1501,minutes:25},{active:true,seconds:10,minutes:0},{active:true,seconds:NaN,minutes:25},
        {active:1,seconds:90,minutes:3},{active:true,seconds:1.5,minutes:3},{active:true,seconds:'90',minutes:3}])
        assert.equal(widgetReading(focus,bad),null)
    assert.equal(widgetReading(focus,null),null)
    assert.deepEqual(widgetReading(cpu,24),{text:'24%',progress:24})
    assert.ok(examples.every(code=>parse(code)))
    assert.equal(new Set(examples.map(code=>parse(code).metric)).size,5)
})
