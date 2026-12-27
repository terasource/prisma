const {test} = require('node:test')
const assert = require('node:assert/strict')
const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const source = readFileSync(resolve(__dirname,'../ui/CalendarIntervals.js'),'utf8').replace('.pragma library','')
const api = new Function(source+'\nreturn {dayBounds,interval,occursOn,conflicts,timeLabel,manualEndError}')()
const timed = (id,start,end,extra={})=>({id,at:Date.parse(start),endsAt:Date.parse(end),...extra})
const base = () => {
    const day = api.dayBounds('2027-01-05')
    const t = minutes => day.start + minutes*60000
    return {day,t}
}
test('half-open intervals mark all intersecting rows, not adjacent or zero-length rows',()=>{
    const {day,t}=base(); const row=(id,a,b)=>({id,at:t(a),endsAt:t(b)})
    const rows=[row('long',60,180),row('nested-one',75,90),row('nested-two',110,120),row('adjacent',180,210),row('same-a',230,260),row('same-b',230,260),row('zero',250,250)]
    assert.deepEqual([...api.conflicts(rows,day)].sort(),['long','nested-one','nested-two','same-a','same-b'])
    assert.equal(api.conflicts(rows.filter(x=>x.id==='long'),day).size,0)
})
test('all-day, reminder, manual point, missing or malformed bounds never fabricate conflicts',()=>{
    const {day,t}=base(); const real={id:'real',at:t(60),endsAt:t(180)}
    const rows=[real,{id:'all',allDay:true,at:t(90),endsAt:t(150)}, {id:'rem',kind:'reminder',at:t(90),endsAt:t(120)},
        {id:'manual',date:'2027-01-05',time:'01:30'}, {id:'missing-end',at:t(90)}, {id:'reverse',at:t(120),endsAt:t(90)},
        {id:'nan',at:NaN,endsAt:t(150)}, {id:'string',at:String(t(100)),endsAt:t(150)}, {id:'no-start',endsAt:t(120)}]
    assert.equal(api.conflicts(rows,day).size,0)
    for (const row of rows.slice(1)) assert.equal(api.interval(row),null,row.id)
})
test('cross-midnight continuation is visible and clipped to each local day; exclusive midnight does not spill',()=>{
    const d1=api.dayBounds('2027-01-05'),d2=api.dayBounds('2027-01-06'),d3=api.dayBounds('2027-01-07')
    const row={id:'carry',date:'2027-01-05',at:d1.end-30*60000,endsAt:d2.start+30*60000}
    const adjacent={id:'ends-midnight',date:'2027-01-05',at:d1.end-90*60000,endsAt:d1.end}
    assert.equal(api.occursOn(row,'2027-01-05',d1),true)
    assert.equal(api.occursOn(row,'2027-01-06',d2),true)
    assert.equal(api.occursOn(row,'2027-01-07',d3),false)
    assert.equal(api.occursOn(adjacent,'2027-01-06',d2),false)
    const morning={id:'morning',at:d2.start+10*60000,endsAt:d2.start+20*60000}
    assert.deepEqual([...api.conflicts([row,adjacent,morning],d2)].sort(),['carry','morning'])
    assert.equal(api.timeLabel(row,d2).continues,true)
    assert.equal(api.timeLabel(row,d1).continuesAfter,true)
    assert.equal(api.timeLabel(adjacent,d1).end,'24:00')
})
test('all-day exclusive end date and point event retain ordinary membership',()=>{
    const all={allDay:true,date:'2027-01-05',endDate:'2027-01-07'}
    assert.equal(api.occursOn(all,'2027-01-05',api.dayBounds('2027-01-05')),true)
    assert.equal(api.occursOn(all,'2027-01-06',api.dayBounds('2027-01-06')),true)
    assert.equal(api.occursOn(all,'2027-01-07',api.dayBounds('2027-01-07')),false)
    assert.equal(api.occursOn({date:'2027-01-06',time:'09:00'},'2027-01-06',api.dayBounds('2027-01-06')),true)
    assert.equal(api.dayBounds('2027-02-30'),null)
    assert.equal(api.dayBounds('bad'),null)
})
test('DST repeated wall time is compared by epoch and local day length follows timezone',()=>{
    const old=process.env.TZ
    try {
        process.env.TZ='America/New_York'
        const fall=api.dayBounds('2027-11-07'),spring=api.dayBounds('2027-03-14')
        assert.equal(fall.end-fall.start,25*3600000)
        assert.equal(spring.end-spring.start,23*3600000)
        const first=timed('first','2027-11-07T05:10:00Z','2027-11-07T05:50:00Z')
        const second=timed('second','2027-11-07T06:10:00Z','2027-11-07T06:50:00Z')
        assert.equal(api.timeLabel(first,fall).start,api.timeLabel(second,fall).start)
        assert.equal(api.conflicts([first,second],fall).size,0)
        const bridge=timed('bridge','2027-11-07T05:45:00Z','2027-11-07T06:15:00Z')
        assert.deepEqual([...api.conflicts([first,second,bridge],fall)].sort(),['bridge','first','second'])
    } finally { if(old===undefined) delete process.env.TZ; else process.env.TZ=old }
})
test('distinct recurrence occurrence IDs are independent and source-filtered arrays never inspect hidden rows',()=>{
    const {day,t}=base()
    const rows=[{id:'occurrence-1',at:t(60),endsAt:t(180),sourceKind:'ics'},
        {id:'occurrence-2',at:t(120),endsAt:t(240),sourceKind:'ics'},
        {id:'local-timed-fixture',at:t(140),endsAt:t(150),sourceKind:'local'}]
    assert.deepEqual([...api.conflicts(rows,day)].sort(),['local-timed-fixture','occurrence-1','occurrence-2'])
    assert.deepEqual([...api.conflicts(rows.filter(x=>x.sourceKind==='ics'),day)].sort(),['occurrence-1','occurrence-2'])
    assert.equal(api.conflicts(rows.filter(x=>x.sourceKind==='local'),day).size,0)
})
test('sweep agrees with direct pairwise oracle for seeded nested, disjoint and clipped intervals',()=>{
    const {day,t}=base()
    let rng=12345
    const next=n=>{rng=(Math.imul(rng,1664525)+1013904223)>>>0;return rng%n}
    for(let trial=0;trial<80;trial++){
        const rows=Array.from({length:50},(_,i)=>{const start=next(1800)-180; return {id:'row-'+i,at:t(start),endsAt:t(start+next(240)+1)}})
        const expected=new Set()
        for(let i=0;i<rows.length;i++) for(let j=i+1;j<rows.length;j++){
            const a=rows[i],b=rows[j]
            if(Math.max(a.at,b.at,day.start)<Math.min(a.endsAt,b.endsAt,day.end)){expected.add(a.id);expected.add(b.id)}
        }
        assert.deepEqual([...api.conflicts(rows,day)].sort(),[...expected].sort())
    }
})

test('optional manual end never defaults or rolls over; exact positive same-day clock order only',()=>{
    assert.equal(api.manualEndError('09:00',''),'')
    assert.equal(api.manualEndError('09:00','09:01'),'')
    assert.equal(api.manualEndError('09:00','09:00'),'order')
    assert.equal(api.manualEndError('23:30','00:30'),'order')
    assert.equal(api.manualEndError('09:00','24:00'),'format')
    assert.equal(api.manualEndError('09:00','9:30'),'format')
    assert.equal(api.manualEndError('09:00','  '),'format')
    assert.equal(api.manualEndError('9:00','10:00'),'format')
    const {day,t}=base()
    const events=[{id:'manual',sourceKind:'local',at:t(60),endsAt:t(120)}, {id:'legacy-point',sourceKind:'local',date:'2027-01-05',time:'01:15'}, {id:'ics',sourceKind:'ics',at:t(75),endsAt:t(90)}]
    assert.deepEqual([...api.conflicts(events,day)].sort(),['ics','manual'])
})
