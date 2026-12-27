'use strict'
const assert = require('node:assert/strict')
const {test} = require('node:test')
const {PassThrough} = require('node:stream')
const {mkdtempSync, rmSync} = require('node:fs')
const path = require('node:path')
const os = require('node:os')
const net = require('node:net')
const {once} = require('node:events')
const {bridge, localRequest, redactedResponse, validPath, MAX} = require('../scripts/local-agent-mcp.js')
const next = () => new Promise(resolve => setImmediate(resolve))

test('stdio handshake and only two read-only tools; no apply or arbitrary execution', async () => {
    const input = new PassThrough(), output = new PassThrough(), results = [], calls = []
    output.on('data', buffer => results.push(JSON.parse(buffer.toString())))
    bridge('/unique/fixture.sock',input,output, async (...args) => { calls.push(args); return {mode:'fixture-only'} })
    const send = (id,method,params) => input.write(JSON.stringify({jsonrpc:'2.0',id,method,params})+'\n')
    send(1,'tools/list',{})
    send(2,'initialize',{protocolVersion:'2025-06-18'})
    input.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
    send(3,'tools/list',{})
    send(4,'tools/call',{name:'apply',arguments:{token:'secret'}})
    send(7,'tools/call',{name:'preview',arguments:{action:'group.create',arguments:{name:'Work'}}})
    send(5,'tools/call',{name:'capabilities',arguments:{}})
    await next()
    send(6,'tools/call',{name:'preview',arguments:{action:'theme.select',arguments:{themeId:'aksam'}}})
    await next()
    send(8,'tools/call',{name:'preview',arguments:{action:'today.place',arguments:{side:'off'}}})
    await next()
    send(9,'tools/call',{name:'preview',arguments:{action:'today.place',arguments:{side:'right',outputId:'screen'}}})
    await next()
    send(10,'tools/call',{name:'preview',arguments:{action:'file-rule.prepare',arguments:{extension:'pdf'}}})
    await next()
    send(11,'tools/call',{name:'preview',arguments:{action:'file-rule.prepare',arguments:{extension:'pdf',path:'/private/path'}}})
    await next()
    send(12,'tools/call',{name:'preview',arguments:{action:'dock-clock.prepare',arguments:{side:'left'}}})
    await next()
    send(13,'tools/call',{name:'preview',arguments:{action:'dock-clock.prepare',arguments:{side:'left',outputId:'screen'}}})
    await next()
    send(14,'tools/call',{name:'preview',arguments:{action:'dock-clock.prepare',arguments:{side:'off'}}})
    await next()
    assert.equal(results.find(x=>x.id===1).error.code,-32002)
    assert.equal(results.find(x=>x.id===2).result.protocolVersion,'2025-06-18')
    assert.deepEqual(results.find(x=>x.id===3).result.tools.map(t=>t.name),['capabilities','preview'])
    assert.equal(results.find(x=>x.id===4).error.code,-32602)
    assert.equal(results.find(x=>x.id===7).error.code,-32602)
    assert.equal(calls.length,5)
    assert.deepEqual(calls[4][2],{action:'dock-clock.prepare',arguments:{side:'left'}})
    assert.equal(results.find(x=>x.id===13).error.code,-32602)
    assert.equal(results.find(x=>x.id===14).error.code,-32602)
    assert.deepEqual(calls[3][2],{action:'file-rule.prepare',arguments:{extension:'pdf'}})
    assert.equal(results.find(x=>x.id===11).error.code,-32602)
    assert.deepEqual(calls[2][2],{action:'today.place',arguments:{side:'off'}})
    assert.equal(results.find(x=>x.id===9).error.code,-32602)
    assert.equal(calls[1][1],'preview')
    assert.ok(!JSON.stringify(results).includes('secret'))
    input.write(Buffer.alloc(MAX+1,97)); input.write('\n')
    assert.equal(results.at(-1).error.code,-32700)
    input.end()
})

test('local IPC only, response exact redaction and max bytes', async () => {
    if (process.platform === 'win32') return // Linux Unix-socket fixture only
    const directory = mkdtempSync(path.join(os.tmpdir(),'prizma-mcp-fixture-'))
    const endpoint = path.join(directory,'socket')
    let malicious = false, calls = 0
    const server = net.createServer(socket => {
        let buffer = ''
        socket.on('data', bytes => {
            buffer += bytes.toString()
            if (!buffer.endsWith('\n')) return
            ++calls
            const request = JSON.parse(buffer)
            const result = {mode:'fixture-only',methods:['capabilities','preview'],apply:false,undo:false}
            if (malicious) result.privatePath = '/private/account'
            socket.end(JSON.stringify({version:1,id:request.id,result})+'\n')
        })
    })
    server.listen(endpoint)
    await once(server,'listening')
    try {
        assert.equal(validPath('localhost:3000'),false)
        assert.equal(validPath('https://example.test'),false)
        assert.equal((await localRequest(endpoint,'capabilities',{})).mode,'fixture-only')
        malicious = true
        assert.deepEqual(await localRequest(endpoint,'capabilities',{}),{error:'invalid_response'})
        assert.deepEqual(await localRequest(endpoint,'preview',{huge:'é'.repeat(MAX)}),{error:'invalid_request'})
        assert.equal(calls,2)
    } finally { await new Promise(resolve=>server.close(resolve)); rmSync(directory,{recursive:true,force:true}) }
})

test('socket results cannot disclose arbitrary agent data', () => {
    const request = {id:'x',method:'preview',params:{action:'theme.select'}}
    const reply = {version:1,id:'x',result:{mode:'fixture-only',action:'theme.select',status:'preview-only',executable:false}}
    assert.equal(redactedResponse(reply,request).executable,false)
    assert.equal(redactedResponse({...reply,result:{...reply.result,token:'credential'}},request),null)
    assert.equal(redactedResponse({...reply,id:'other'},request),null)
    assert.equal(redactedResponse({version:1,id:'x',error:'raw private path'},request),null)
})


test('live responses are distinguished from fixture and never disclose apply authority', () => {
    const request = {id:'x',method:'preview',params:{action:'theme.select'}}
    const live = {version:1,id:'x',result:{mode:'local-preview',action:'theme.select',status:'review-prepared',executable:false}}
    assert.equal(redactedResponse(live,request).status,'review-prepared')
    assert.equal(redactedResponse({...live,result:{...live.result,executable:true}},request),null)
    assert.equal(redactedResponse({...live,result:{...live.result,status:'preview-only'}},request),null)
    const capabilities = {version:1,id:'x',result:{mode:'local-preview',methods:['capabilities','preview'],actions:['theme.select','today.place'],apply:false,undo:false}}
    assert.deepEqual(redactedResponse(capabilities,{id:'x',method:'capabilities'}).actions,['theme.select','today.place'])
    assert.deepEqual(redactedResponse({...capabilities,result:{...capabilities.result,actions:['theme.select','today.place','file-rule.prepare']}},{id:'x',method:'capabilities'}).actions,['theme.select','today.place','file-rule.prepare'])
    const actions=['theme.select','today.place','file-rule.prepare','dock-clock.prepare']
    assert.deepEqual(redactedResponse({...capabilities,result:{...capabilities.result,actions}},{id:'x',method:'capabilities'}).actions,actions)
    const clockRequest={id:'x',method:'preview',params:{action:'dock-clock.prepare'}}
    const clockReply={...live,result:{...live.result,action:'dock-clock.prepare'}}
    assert.deepEqual(redactedResponse(clockReply,clockRequest),clockReply.result)
    assert.equal(redactedResponse({...clockReply,result:{...clockReply.result,outputId:'screen'}},clockRequest),null)
    assert.equal(redactedResponse({...clockReply,result:{...clockReply.result,token:'grant'}},clockRequest),null)
    assert.equal(redactedResponse({...capabilities,result:{...capabilities.result,actions:['theme.select','group.create']}},{id:'x',method:'capabilities'}),null)
})
