const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const assert = require('node:assert/strict')
const {test} = require('node:test')
const vm = require('node:vm')
const intervals = vm.createContext({})
vm.runInContext(readFileSync(resolve(__dirname, '../ui/CalendarIntervals.js'), 'utf8').replace('.pragma library',''),intervals)
const context = vm.createContext({Calendar:intervals})
vm.runInContext(readFileSync(resolve(__dirname, '../ui/TodayData.js'), 'utf8').replace('.pragma library','').replace(/\.import[^\n]*/g,''),context)
const plain = value => JSON.parse(JSON.stringify(value))

test('today agenda handles all-day and recent events, sorts and caps, never projects links or IDs', () => {
    const now = new Date(2026,11,27,13,10,22)
    const date = context.dateKey(now)
    const rows = [
      {title:'Tomorrow',date:'2026-12-28',time:'15:00'},
      {title:'Earlier',date,time:'12:59'},
      {title:'Third',date,time:'15:00',link:'https://private.invalid',id:'private-id'},
      {title:'All day',date,allDay:true,link:'secret'},
      {title:'In progress',date,time:'13:02'},
      {title:'Later',at:new Date(2026,11,27,16,00).getTime(),date,time:'01:00'},
      {title:'Invalid',date,time:'25:10'},
      {title:'Reminder',date,time:'13:30',kind:'reminder'}
    ]
    const found = plain(context.agenda(rows,now))
    assert.equal(found.total,4)
    assert.deepEqual(found.rows,[{title:'All day',time:'',allDay:true},{title:'In progress',time:'13:02',allDay:false},{title:'Third',time:'15:00',allDay:false}])
    assert.equal(JSON.stringify(found).includes('private'),false)
    assert.deepEqual(plain(context.agenda(rows,null)),{total:0,rows:[]})
})
test('tasks and cached snapshots omit private metadata and reject missing data',()=>{
    const list = plain(context.tasks([
      {title:'A',completed:false,id:'secret',projectPath:'/private/project'},
      {title:'B',completed:true}, {title:'C',completed:false}, {title:'D',completed:false},
      {title:'Unknown state'}, {title:'',completed:false}
    ]))
    assert.deepEqual(list,{total:3,rows:[{title:'A'},{title:'C'}]})
    for (const invalid of [-1,101,NaN,Infinity,null,'25']) assert.equal(context.percent(invalid),null)
    assert.equal(context.percent(0),0)
    assert.equal(context.percent(99.5),100)
    assert.equal(context.temperature(null),null)
    assert.equal(context.weather({city:'No value'}),null)
    assert.deepEqual(plain(context.weather({temperature:-3,city:'Fixture',high:5,low:null,request:'secret'})),{temperature:-3,city:'Fixture',condition:'',high:5,low:null})
    assert.equal(context.media({available:false,title:'hidden'}),null)
    assert.deepEqual(plain(context.media({available:true,title:'Music',artist:'Artist',playing:true,artwork:'private-url'})),{title:'Music',artist:'Artist',playing:true})
})
test('display projection sanitizes control marks and restricted shortcuts cannot fire',()=>{
    assert.equal(context.text('hi\u202e\n there\u0000 world'),'hi there world')
    assert.equal(context.text('a'.repeat(101)).length,100)
    for(const accepted of ['calendar','dashboard','focus','activity','metrics','battery','overview']){
        assert.equal(context.shortcut(accepted,false),true)
        assert.equal(context.shortcut(accepted,true),false)
    }
    for(const rejected of ['launch','settings','clipboard','https://example.com','']) assert.equal(context.shortcut(rejected,false),false)
})

test('local Today preferences are bounded exact card IDs and preserve malformed raw input', () => {
    assert.deepEqual(plain(context.readHidden('')), [])
    assert.equal(context.readHidden('["weather","weather"]'), null)
    assert.equal(context.readHidden('["unknown"]'), null)
    assert.equal(context.readHidden('["clock"]'), null)
    assert.equal(context.readHidden('x'.repeat(300)), null)
    assert.equal(context.toggleHidden('broken', 'weather'), null)
    const a = context.toggleHidden('', 'weather')
    assert.equal(a, '["weather"]')
    assert.equal(context.toggleHidden(a, 'media'), '["weather","media"]')
    assert.equal(context.toggleHidden(a, 'weather'), '[]')
    assert.equal(context.toggleHidden(a, 'clock'), null)
})

test('Today ordering uses a bounded permutation and moves enabled cards across hidden slots', () => {
    const original = ['weather','agenda','tasks','focus','media','system']
    assert.deepEqual(plain(context.readOrder('')), original)
    for (const invalid of ['[]', 'null', 'bad', '["clock"]', JSON.stringify(original.slice(1)), JSON.stringify([...original.slice(1),'agenda']), 'x'.repeat(257)])
        assert.equal(context.readOrder(invalid), null)
    assert.equal(context.moveOrder('', '["agenda"]', 'agenda', 1), null)
    assert.equal(context.moveOrder('', '["agenda"]', 'weather', -1), null)
    assert.equal(context.moveOrder('', '[]', 'clock', 1), null)
    assert.equal(context.moveOrder('', '[]', 'media', 2), null)
    assert.equal(context.moveOrder('', 'bad', 'weather', 1), null)
    assert.equal(context.moveOrder('bad', '[]', 'weather', 1), null)
    assert.equal(context.moveOrder('', '["agenda"]', 'weather', 1), '["tasks","agenda","weather","focus","media","system"]')
    const moved = context.moveOrder('', '["agenda"]', 'system', -1)
    assert.equal(moved, '["weather","agenda","tasks","focus","system","media"]')
    assert.equal(context.moveOrder(moved, '["agenda"]', 'system', 1), JSON.stringify(original))
})

test('Today countdown requests identify only explicit start, pause, and resume states', () => {
    const state = {showStopwatch:false,timerRunning:false,focusSessionStarted:false,timerFinished:false,timerMinutes:25,remainingSeconds:1500}
    assert.equal(context.focusAction(state),'start')
    assert.equal(context.focusAction({...state,timerRunning:true,focusSessionStarted:true,remainingSeconds:900}),'pause')
    assert.equal(context.focusAction({...state,focusSessionStarted:true,remainingSeconds:900}),'resume')
    assert.equal(context.focusAction({...state,timerFinished:true,remainingSeconds:0}),'start')
    for (const invalid of [null, {}, {...state,showStopwatch:true}, {...state,showStopwatch:undefined}, {...state,timerRunning:true}, {...state,timerRunning:true,focusSessionStarted:true,remainingSeconds:0}, {...state,focusSessionStarted:true,timerFinished:true}, {...state,focusSessionStarted:true,remainingSeconds:0}, {...state,timerMinutes:0}, {...state,remainingSeconds:NaN}, {...state,remainingSeconds:-1}])
        assert.equal(context.focusAction(invalid),'')
})

test('Today drag inserts at enabled target rank, leaving hidden slots fixed', () => {
    const order = '["weather","agenda","tasks","focus","media","system"]'
    assert.equal(context.dropOrder('', '["agenda","media"]', 'weather', 'system'), '["tasks","agenda","focus","system","media","weather"]')
    assert.equal(context.dropOrder('', '["agenda","media"]', 'system', 'weather'), '["system","agenda","weather","tasks","media","focus"]')
    assert.equal(context.dropOrder(order, '[]', 'tasks', 'focus'), context.moveOrder(order, '[]', 'tasks', 1))
    for (const [raw, hidden, from, target] of [[order,'[]','clock','weather'], [order,'[]','weather','clock'], [order,'[]','weather','weather'], [order,'["agenda"]','agenda','weather'], [order,'["agenda"]','weather','agenda'], ['bad','[]','system','weather'], [order,'bad','system','weather'], [order,'[]','system','missing']])
        assert.equal(context.dropOrder(raw, hidden, from, target), null)
})

test('Today density is a separate bounded enum with explicit normal reset', () => {
    assert.equal(context.readDensity(''), 'normal')
    assert.equal(context.readDensity('normal'), 'normal')
    assert.equal(context.readDensity('compact'), 'compact')
    for (const invalid of [null, undefined, {}, [], 'COMPACT', ' compact', 'bad', 'x'.repeat(257)])
        assert.equal(context.readDensity(invalid), null)
    assert.equal(context.changeDensity('', 'compact'), 'compact')
    assert.equal(context.changeDensity('compact', 'normal'), '')
    assert.equal(context.changeDensity('bad', 'normal'), '')
    assert.equal(context.changeDensity('bad', 'compact'), null)
    assert.equal(context.changeDensity('', 'bad'), null)
    assert.equal(context.changeDensity('compact', 'compact'), null)
    assert.equal(context.changeDensity('', 'normal'), null)
})

test('active screen time accepts only matching local-day observed aggregates', () => {
    const now = new Date(2026, 11, 27, 13, 10, 22)
    const today = context.dateKey(now)
    const week = [{date: '2026-12-26', seconds: 50000}, {date: today, seconds: 7500, project:'/private/path'}]
    const observed = (rows, seconds, at=now) => context.screenTime(context.screenTimeSnapshot(rows, seconds), at)
    assert.deepEqual(plain(context.screenTimeSnapshot(week, 7500)), {date:today, seconds:7500})
    assert.equal(observed(week, 7500), 7500)
    assert.equal(observed([{date: today, seconds: 0}], 0), 0)
    for (const invalid of [-1, 1.5, Infinity, NaN, null, '7500', 50000])
        assert.equal(observed([{date: today, seconds: invalid}], invalid), null)
    assert.equal(observed(week, 7501), null)
    assert.equal(observed(week, 7500, new Date(2026, 11, 28, 0, 0, 1)), null)
    assert.equal(observed([{ date: today, seconds: 7500 }, { date: '2026-12-26', seconds: 1 }], 1), null)
    assert.equal(observed(week, 7500, null), null)
    assert.equal(observed([], 0), null)
    assert.equal(observed(Array(8).fill(week[1]), 7500), null)
    // Actual elapsed time, including a 25-hour day where DST ends locally.
    const fallDay = new Date(2026,10,1,23,59,59)
    const elapsed = Math.floor((fallDay - new Date(2026,10,1))/1000)
    const fall = {date: context.dateKey(fallDay),seconds:elapsed}
    assert.equal(observed([fall],elapsed,fallDay),elapsed)
    assert.equal(observed([{...fall,seconds:elapsed+1}],elapsed+1,fallDay),null)
})

test('network rates require a recent valid sample and retain only measured byte rates', () => {
    const now = new Date(2026,11,27,13,5,0)
    const valid = {networkRateValid:true,networkSampledAt:now.getTime()-2000,rxBytesPerSecond:0,txBytesPerSecond:2048,device:'eth0'}
    assert.deepEqual(plain(context.networkRates(valid,now)),{down:0,up:2048})
    for (const bad of [{networkRateValid:false},{networkRateValid:'true'},
        {networkSampledAt:now.getTime()-6001},{networkSampledAt:now.getTime()+1},
        {networkSampledAt:0},{rxBytesPerSecond:-1},{txBytesPerSecond:null},
        {rxBytesPerSecond:Infinity},{txBytesPerSecond:'0'},{rxBytesPerSecond:0.1}]) {
        assert.equal(context.networkRates({...valid,...bad},now),null)
    }
    assert.equal(context.networkRates(valid,null),null)
    assert.equal(context.networkRates({},now),null)
})

test('week agenda covers seven local days with bounded labels and cross-midnight intervals', () => {
    const now = new Date(2026,11,29,12,0)
    const at = (day,hour) => new Date(2026,11,day,hour).getTime()
    const rows = [
      {title:'Continuing',at:at(28,23),endsAt:at(29,3),date:'2026-12-28',time:'23:00',id:'secret'},
      {title:'Past today',date:'2026-12-29',time:'06:00'},
      {title:'Two days',date:'2026-12-30',endDate:'2027-01-01',allDay:true},
      {title:'New year',date:'2027-01-01',time:'09:00',link:'https://private.invalid'},
      {title:'Last day',date:'2027-01-04',time:'02:00'},
      {title:'Beyond',date:'2027-01-05',time:'02:00'},
      {title:'Remind',kind:'reminder',date:'2027-01-02',time:'10:00'},
      {title:'Malformed',date:'2026-12-32',endDate:'2027-01-05',allDay:true},
      {title:'Invalid clock',date:'2027-01-02',time:'24:00'}
    ]
    const found = plain(context.weekAgenda(rows,context.dateKey(now)))
    assert.deepEqual(found.map(day=>[day.date,day.total]),[
      ['2026-12-29',2],['2026-12-30',1],['2026-12-31',1],['2027-01-01',1],
      ['2027-01-02',0],['2027-01-03',0],['2027-01-04',1]])
    assert.deepEqual(found[0].first,{title:'Continuing',time:'',allDay:false,continues:true})
    assert.deepEqual(found[2].first,{title:'Two days',time:'',allDay:true,continues:false})
    assert.deepEqual(found[3].first,{title:'New year',time:'09:00',allDay:false,continues:false})
    assert.equal(found[4].first,null)
    assert.equal(JSON.stringify(found).includes('secret'),false)
    assert.equal(JSON.stringify(found).includes('private.invalid'),false)
    assert.deepEqual(plain(context.weekAgenda([],null)),[])
})

test('week projection follows actual local day boundaries across DST and ignores stale epoch labels',()=>{
    const now = new Date(2026,2,27,12,0)
    const crossing={title:'Night',date:'1900-01-01',time:'01:00',at:new Date(2026,2,28,23,30).getTime(),endsAt:new Date(2026,2,30,0,0).getTime()}
    const found=plain(context.weekAgenda([crossing],context.dateKey(now)))
    assert.equal(found.length,7)
    assert.equal(found[1].first.time,'23:30')
    assert.equal(found[2].first.continues,true)
    assert.equal(found[3].total,0,'exact next midnight is exclusive')
    assert.equal(found[3].date,'2026-03-30')
})

test('quick settings links require known real capabilities and exact destinations',()=>{
    const fn=()=>{}
    const panel={mirror:false,organizerPreviewOnly:false,safeMode:false,presentationMode:false,
      batteryPercent:75,toggle:fn,session:{audioReady:true,setVolume:fn,toggleMute:fn},
      studio:{refreshAudio:fn,setPlayerVolume:fn,mutePlayer:fn,selectAudio:fn}}
    const modes=(state,allowed=true,existingBattery=false)=>plain(context.quickShortcuts(state,allowed,existingBattery))
    assert.deepEqual(modes(panel),['controls','mixer','battery'])
    assert.deepEqual(modes(panel,true,true),['controls','mixer'])
    assert.deepEqual(modes({...panel,studio:null}),['controls','battery'])
    assert.deepEqual(modes({...panel,session:{audioReady:true},batteryPercent:-1}),[])
    assert.deepEqual(modes({...panel,session:{audioReady:false,devices:{wifiReady:true},toggleDevice:fn},batteryPercent:-1}),['controls'])
    assert.deepEqual(modes({...panel,session:{audioReady:false,devices:{brightness:0},setBrightness:fn},batteryPercent:-1}),['controls'])
    assert.deepEqual(modes({...panel,session:{audioReady:false,devices:{wifiReady:'true'},toggleDevice:fn},batteryPercent:-1}),[])
    assert.deepEqual(modes({...panel,session:{audioReady:false,devices:{powerProfiles:['balanced']},setPowerProfile:fn},batteryPercent:-1}),['controls'])
    for(const denied of [{mirror:true},{organizerPreviewOnly:true},{safeMode:true},{presentationMode:true},{mirror:undefined},{toggle:null}])
        assert.deepEqual(modes({...panel,...denied}),[])
    assert.deepEqual(modes(panel,false),[])
    assert.equal(context.shortcut('controls',false,['controls']),true)
    assert.equal(context.shortcut('mixer',false,['controls']),false)
    assert.equal(context.shortcut('controls',true,['controls']),false)
    assert.equal(context.shortcut('launch',false,['launch']),false)
})
