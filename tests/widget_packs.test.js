const {readFileSync}=require('node:fs')
const {resolve}=require('node:path')
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {parse,encode,valid,preflight,decodeStore,install,remove,move,exportCode,metricValue,widgetReading,networkReading,sampleReading,examples,example,maxCode,maximum}=new Function("Today",
    readFileSync(resolve(__dirname,'../ui/WidgetPacks.js'),'utf8').replace('.pragma library','').replace('.import "TodayData.js" as Today','') +
    '\nreturn {parse,encode,valid,preflight,decodeStore,install,remove,move,exportCode,metricValue,widgetReading,networkReading,sampleReading,examples,example,maxCode,maximum}')(new Function("Calendar",readFileSync(resolve(__dirname,'../ui/TodayData.js'),'utf8').replace('.pragma library','').replace('.import "CalendarIntervals.js" as Calendar','')+'\nreturn {networkRates}')(new Function(readFileSync(resolve(__dirname,'../ui/CalendarIntervals.js'),'utf8').replace('.pragma library','')+'\nreturn {dayBounds,interval,occursOn,timeLabel}')()))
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
    assert.equal(new Set(examples.map(code=>parse(code).metric)).size,8)
})


test('home volume available percentage is declarative, bounded and never exposes bytes or paths',()=>{
    const disk={...cpu,id:'community.widget.home-disk-free',metric:'homeDiskFree',style:'bar'}
    assert.deepEqual(parse(encode(disk)),disk)
    assert.ok(parse(encode({...disk,style:'number'})))
    assert.equal(encode({...disk,style:'bytes'}),'')
    assert.equal(parse(JSON.stringify({...disk,path:'/private/home'})),null)
    assert.equal(parse(JSON.stringify({...disk,metric:'diskTotal'})),null)
    assert.equal(parse(JSON.stringify({...disk,metric:'rxBytesPerSecond'})),null)
    assert.deepEqual(sampleReading(disk),{text:'42%',progress:42})
    assert.deepEqual(widgetReading(disk,{total:1_000_000,free:250_000}),{text:'25%',progress:25})
    assert.deepEqual(widgetReading(disk,{total:1_000_000,free:0}),{text:'0%',progress:0})
    assert.deepEqual(widgetReading(disk,{total:100,free:100}),{text:'100%',progress:100})
    assert.deepEqual(widgetReading(disk,{total:3,free:2}),{text:'67%',progress:67})
    for(const bad of [null,25,{}, {total:0,free:0},{total:100,free:-1},{total:100,free:101},{total:'100',free:25},{total:100,free:'25'},{total:Infinity,free:25},{total:Number.MAX_SAFE_INTEGER+1,free:25},{total:100,free:2.5}])
        assert.equal(widgetReading(disk,bad),null,JSON.stringify(bad))
    assert.equal(metricValue(disk,{homeDiskFree:42}),null,'disk requires validated pair, not an arbitrary scalar')
    assert.ok(examples.some(code=>parse(code).metric==='homeDiskFree'))
})

test('installed order changes by a single exact adjacent move without changing manifests',()=>{
    const second={...cpu,id:'community.widget.clock',metric:'clock',style:'number'}
    const third={...cpu,id:'community.widget.focus',metric:'focus'}
    const list=[cpu,second,third], raw=JSON.stringify(list)
    assert.deepEqual(decodeStore(move(raw,second.id,-1)).packs,[second,cpu,third])
    assert.deepEqual(decodeStore(move(raw,second.id,1)).packs,[cpu,third,second])
    assert.deepEqual(decodeStore(move(move(raw,second.id,1),second.id,-1)).packs,list)
    for (const [id,delta] of [[cpu.id,-1],[third.id,1],['missing',1],[second.id,0],[second.id,2],[second.id,'1'],[second.id,NaN],[{id:second.id},1]])
        assert.equal(move(raw,id,delta),null)
    for (const malformed of ['{broken',JSON.stringify([cpu,second,second]),JSON.stringify([{...cpu,script:'evil'},second]),' '.repeat(maximum*maxCode*2+1)])
        assert.equal(move(malformed,second.id,-1),null)
})

test('network manifest is number only, explicitly opted in, and shares the existing fresh byte rates',()=>{
    const down={...cpu,id:'community.widget.network-down',metric:'networkDown',style:'number'}
    const up={...down,id:'community.widget.network-up',metric:'networkUp'}
    const now=new Date(2026,11,27,13,5,0)
    const valid={networkRateValid:true,networkSampledAt:now.getTime()-2000,rxBytesPerSecond:512,txBytesPerSecond:2048,interface:'private0'}
    for(const pack of [down,up]) {
        assert.deepEqual(parse(encode(pack)),pack)
        assert.equal(encode({...pack,style:'bar'}),'')
        assert.equal(parse(JSON.stringify({...pack,networkInterface:'private0'})),null)
        assert.ok(sampleReading(pack).bytesPerSecond>0)
        assert.equal(networkReading(pack,valid,now,false),null)
        assert.equal(networkReading(pack,valid,now,undefined),null)
        assert.equal(networkReading(pack,valid,now,'true'),null)
        for (const bad of [{networkRateValid:false},{networkSampledAt:now.getTime()-6001},
            {networkSampledAt:now.getTime()+1},{networkSampledAt:0},{rxBytesPerSecond:-1},{txBytesPerSecond:null}])
            assert.equal(networkReading(pack,{...valid,...bad},now,true),null)
    }
    assert.deepEqual(networkReading(down,valid,now,true),{bytesPerSecond:512,progress:null})
    assert.deepEqual(networkReading(up,valid,now,true),{bytesPerSecond:2048,progress:null})
    assert.deepEqual(networkReading(up,{...valid,txBytesPerSecond:0},now,true),{bytesPerSecond:0,progress:null})
    assert.equal(networkReading(cpu,valid,now,true),null)
    assert.equal(widgetReading(down,valid),null,'raw metrics cannot bypass the opt-in and freshness path')
    assert.ok(!encode(down).includes('private0')&&!encode(down).includes('512'))
})

test('widget preflight explains exactly one host-allowlisted reading and no permission grant',()=>{
    const expected={cpu:'cpuPercent',memory:'memoryPercent',battery:'batteryPercent',clock:'localClock',
        focus:'countdownRemaining',homeDiskFree:'homeAvailablePercent',networkDown:'downloadRate',networkUp:'uploadRate'}
    for(const [metric, reading] of Object.entries(expected)) {
        const pack={...cpu,metric,style:'number'}
        assert.deepEqual(preflight(pack),{reading,requiresExistingNetworkOptIn:metric.startsWith('network')})
    }
    for(const bad of [null, {...cpu,script:'bad'}, {...cpu,path:'/private'}, {...cpu,url:'https://bad.invalid'},
        {...cpu,provider:'dynamic'}, {...cpu,permissions:['network']},{...cpu,metric:'clipboard'}])
        assert.equal(preflight(bad),null)
})
