const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.resolve(__dirname, '../ui/AgentCommandPolicy.js'), 'utf8').replace('.pragma library', '')
const { parseRequest, mayApply } = Function(source + '\nreturn {parseRequest,mayApply};')()
const token = 'a'.repeat(48)
const req = (method, params) => JSON.stringify({version:1,id:'req_1',method,params})
const theme = {action:'theme.select',arguments:{themeId:'aurora'}}
const apply = () => parseRequest(req('apply',{token}))

test('local command envelope accepts only versioned exact allowlisted intents', () => {
    assert.equal(parseRequest(req('capabilities',{})).method,'capabilities')
    assert.deepEqual(parseRequest(req('preview',theme)).params,theme)
    assert.ok(parseRequest(req('preview',{action:'group.rule',arguments:{selectionId:'selection_1',groupId:'g2',extension:'pdf'}})))
    assert.equal(parseRequest(req('preview',{action:'group.rule',arguments:{selectionId:'/home/user/file',groupId:'g2',extension:'pdf'}})),null)
    assert.equal(parseRequest(req('preview',{action:'shell.execute',arguments:{command:'ls'}})),null)
    assert.equal(parseRequest(req('preview',{...theme,command:'ls'})),null)
    assert.equal(parseRequest(req('preview',{action:'theme.select',arguments:{themeId:'../../unsafe'}})),null)
    assert.equal(parseRequest(req('apply',{token,approved:true})),null)
    assert.equal(parseRequest(req('apply',{token:'short'})),null)
    assert.equal(parseRequest('x'.repeat(16385)),null)
    assert.equal(parseRequest('{"version":2,"id":"a","method":"capabilities","params":{}}'),null)
})

test('a preview token cannot authorize a write by itself, after revision changes or across expiry', () => {
    const record = {token,revision:'r1',expiresAt:10000,used:false,approved:true,preview:parseRequest(req('preview',theme))}
    assert.equal(mayApply(record, apply(), 'r1', 9000, true),true)
    assert.equal(mayApply(record, apply(), 'r1', 9000, false),false)
    assert.equal(mayApply({...record,approved:false}, apply(), 'r1', 9000, true),false)
    assert.equal(mayApply({...record,used:true}, apply(), 'r1', 9000,true),false)
    assert.equal(mayApply(record, apply(), 'r2', 9000,true),false)
    assert.equal(mayApply(record, apply(), 'r1',10000,true),false)
    assert.equal(mayApply(record, parseRequest(req('apply',{token:'b'.repeat(48)})),'r1',9000,true),false)
})

test('bounded global Today placement wire shape', () => {
    for (const side of ['left','right','off']) assert.ok(parseRequest(req('preview',{action:'today.place',arguments:{side}})))
    for (const args of [{side:'north'},{side:'right',outputId:'screen'}, {side:'left',approved:true}, {side:['left']}, {}]) assert.equal(parseRequest(req('preview',{action:'today.place',arguments:args})),null)
})

test('file-rule preparation has a single bounded suffix and no destination', () => {
    const preview = parseRequest(req('preview',{action:'file-rule.prepare',arguments:{extension:'pdf'}}))
    assert.ok(preview)
    assert.equal(mayApply({token,revision:'r1',expiresAt:10000,used:false,approved:true,preview},apply(),'r1',9000,true),false)
    for (const args of [{extension:'PDF'}, {extension:'.pdf'}, {extension:'pdf,exe'}, {extension:'../pdf'}, {extension:'a'.repeat(13)}, {extension:'pdf',groupId:'g1'}, {extension:'pdf',path:'/private/path'}, {extension:['pdf']},{}])
        assert.equal(parseRequest(req('preview',{action:'file-rule.prepare',arguments:args})),null)
})

test('external dock clock is exact preview only, never a token authorized apply', () => {
    for (const side of ['left','right']) {
        const preview = parseRequest(req('preview',{action:'dock-clock.prepare',arguments:{side}}))
        assert.ok(preview)
        assert.equal(mayApply({token,revision:'r1',expiresAt:10000,used:false,approved:true,preview},apply(),'r1',9000,true),false)
    }
    for (const args of [{side:'off'},{side:'LEFT'},{side:'left',outputId:'screen'},{side:'left',approved:true},{side:['left']},{}])
        assert.equal(parseRequest(req('preview',{action:'dock-clock.prepare',arguments:args})),null)
})
