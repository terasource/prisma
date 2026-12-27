const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.join(__dirname,'../ui/DiagnosticSummary.js'),'utf8').replace('.pragma library','')
const { buildSummary } = Function(source+'\nreturn {buildSummary}')()
const now = Date.UTC(2026,11,27,12,34,56)
const data = {
    nativeShell:false, os:'linux', releaseVersion:'0.2.5', appVersion:'9.9.9',
    kwinAvailable:true, hasOverview:true,
    checks:{chromium:'present',chromiumHost:'listening',firefox:'invalid',firefoxHost:'stopped',kate:true,kateConnection:'no-response'},
    observations:{staticAt:now-1000,kateAt:now-2000,browserReplyAt:now-2500,
        browserReplies:{chrome:'replied',chromium:'no-endpoint',firefox:'no-reply'}},
    obsSupported:true,obsConnection:'auth-failed',obsReady:false,obsConnectionAt:now-3333
}
test('fixed status snapshot reports explicit adapter codes and UTC observation times',()=>{
    const summary=buildSummary(data,now,false)
    assert.match(summary,/^Prizma integration diagnostics v1\nCaptured UTC: 2026-12-27T12:34:56\.000Z$/m)
    for(const line of [
        'Platform: kde-linux','Prizma version: 0.2.5','OS version: unreported','KWin bridge: connected',
        'Chrome/Chromium manifest: present','Chrome/Chromium listener: listening',
        'Firefox manifest: invalid','Firefox listener: stopped',
        'Browser/Kate installation observed UTC: 2026-12-27T12:34:55.000Z',
        'Chrome reply: replied','Chromium reply: no-endpoint','Firefox reply: no-reply',
        'Browser reply observed UTC: 2026-12-27T12:34:53.500Z',
        'Kate plugin: present','Kate connection: no-response','Kate connection observed UTC: 2026-12-27T12:34:54.000Z',
        'OBS connection: auth-failed','OBS connection observed UTC: 2026-12-27T12:34:52.667Z'
    ]) assert.ok(summary.split('\n').includes(line),line)
    assert.ok(summary.length<1800)
})
test('copy summary is a projection, never raw status, URL, path, title, token or malicious field',()=>{
    const raw='SECRET https://private.example/home /home/alp/key password=1234\nTOKEN'
    const hostile={...data,releaseVersion:raw,appVersion:'0.2.5\n'+raw,os:'foo '+raw,
        windowTitle:raw,url:raw,password:raw,obsState:raw,status:raw,rawLog:raw,
        obsConnection:'auth-failed '+raw,obsConnectionAt:'2026-12-27 '+raw,
        checks:{chromium:'present '+raw,chromiumHost:raw,firefox:raw,firefoxHost:raw,kate:raw,kateConnection:raw,extra:raw},
        observations:{staticAt:raw,kateAt:now+50000,browserReplyAt:now-1000,
            browserReplies:{chrome:raw,firefox:raw,chromium:raw,other:raw},paths:[raw],hosts:[raw]}}
    const summary=buildSummary(hostile,now,false)
    for(const word of ['SECRET','private.example','/home/','password=','TOKEN','windowTitle','rawLog','other:']) assert.ok(!summary.includes(word),word)
    assert.match(summary,/Prizma version: unreported/)
    assert.match(summary,/Platform: unknown/)
    assert.match(summary,/OBS connection: unknown/)
    assert.match(summary,/OBS connection observed UTC: unreported/)
    const allowedPlatform=buildSummary({...hostile,os:'linux'},now,false)
    assert.match(allowedPlatform,/Chrome\/Chromium manifest: unknown/)
    assert.match(allowedPlatform,/Kate plugin: unknown/)
    assert.match(allowedPlatform,/Chrome reply: unknown/)
})
test('stale or unsupported data never becomes a live claim, private snapshots cannot be created',()=>{
    const old=buildSummary({...data,observations:{...data.observations,browserReplyAt:now-60001}},now,false)
    assert.match(old,/Chrome reply: expired/)
    assert.match(old,/Browser reply observed UTC: expired/)
    assert.ok(!old.includes('replied'))
    const native=buildSummary({...data,nativeShell:true,os:'osx',obsSupported:false},now,false)
    assert.match(native,/Platform: macos/)
    assert.match(native,/KWin bridge: unsupported/)
    assert.match(native,/Kate connection: unsupported/)
    assert.match(native,/Chrome\/Chromium manifest: unsupported/)
    assert.match(native,/OBS connection: unsupported/)
    assert.ok(!native.includes('2026-12-27T12:34:55.000Z'))
    const conflict=buildSummary({...data,obsConnection:'connected',obsReady:false},now,false)
    assert.match(conflict,/OBS connection: unknown/)
    assert.equal(buildSummary(data,now,true),'')
    assert.equal(buildSummary(data,NaN,false),'')
    assert.equal(buildSummary(data,'not an instant',false),'')
})
