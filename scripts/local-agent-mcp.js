#!/usr/bin/env node
'use strict'

// Minimal MCP stdio frontend. It never starts a listener, process, or network
// service. An explicitly configured local socket is its only destination.
const net = require('node:net')
const {randomUUID} = require('node:crypto')
const {TextDecoder} = require('node:util')
const MAX = 16 * 1024
const PROTOCOLS = ['2024-11-05', '2025-03-26', '2025-06-18']
const ACTIONS = ['theme.select','today.place','file-rule.prepare','dock-clock.prepare']
const ERROR_CODES = ['invalid_request', 'invalid_frame', 'unsupported_method', 'preview_unsupported']
const object = value => value && typeof value === 'object' && !Array.isArray(value)
const exact = (value, keys) => object(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key))
const pattern = source => ({type: 'string', pattern: source})
const argsSchema = properties => ({type: 'object', properties, required: Object.keys(properties), additionalProperties: false})
const themeArgs = argsSchema({themeId: pattern('^[a-z0-9][a-z0-9._-]{0,63}$')})
const todayArgs = argsSchema({side:{type:'string',enum:['left','right','off']}})
const fileRuleArgs = argsSchema({extension:pattern('^[a-z0-9]{1,12}$')})
const dockClockArgs = argsSchema({side:{type:'string',enum:['left','right']}})
const intentSchema = {type:'object', oneOf:[argsSchema({action:{const:'theme.select'},arguments:themeArgs}), argsSchema({action:{const:'today.place'},arguments:todayArgs}), argsSchema({action:{const:'file-rule.prepare'},arguments:fileRuleArgs}), argsSchema({action:{const:'dock-clock.prepare'},arguments:dockClockArgs})]}
const validIntent = intent => exact(intent,['action','arguments']) && (intent.action === 'theme.select'
    ? exact(intent.arguments,['themeId']) && typeof intent.arguments.themeId === 'string' && /^[a-z0-9][a-z0-9._-]{0,63}$/.test(intent.arguments.themeId)
    : intent.action === 'today.place' ? exact(intent.arguments,['side']) && ['left','right','off'].includes(intent.arguments.side)
    : intent.action === 'dock-clock.prepare' ? exact(intent.arguments,['side']) && ['left','right'].includes(intent.arguments.side)
    : intent.action === 'file-rule.prepare' && exact(intent.arguments,['extension']) && typeof intent.arguments.extension === 'string' && /^[a-z0-9]{1,12}$/.test(intent.arguments.extension))
const tools = [
    {name: 'capabilities', description: 'Read-only capability report; no executable actions.', inputSchema: argsSchema({})},
    {name: 'preview', description: 'Submit a bounded preview-only intent. A live local panel accepts built-in theme.select global Today placement today.place, file-rule.prepare for a single extension, or dock-clock.prepare for global clock side; all require a separate local user action (Apply or choose folder/group and Start). No token or automatic application.',
        inputSchema: intentSchema}
]

function validPath(path) {
    return typeof path === 'string' && path.length > 1 && path.length <= 240 && !/[\0\r\n]/.test(path)
        && (path.startsWith('/') && !path.startsWith('//') || path.startsWith('\\\\.\\pipe\\'))
}
function decoded(bytes) { return JSON.parse(new TextDecoder('utf-8', {fatal: true}).decode(bytes)) }
function redactedResponse(reply, request) {
    // A socket responder cannot inject arbitrary text, identifiers, or URLs into MCP.
    if (!object(reply) || reply.version !== 1 || reply.id !== request.id) return null
    if (exact(reply, ['version', 'id', 'error']) && ERROR_CODES.includes(reply.error)) return {error: reply.error}
    if (!exact(reply, ['version', 'id', 'result'])) return null
    const result = reply.result
    if (request.method === 'capabilities' && exact(result, ['mode','methods','apply','undo']) && result.mode === 'fixture-only'
        && Array.isArray(result.methods) && result.methods.length === 2 && result.methods[0] === 'capabilities' && result.methods[1] === 'preview'
        && result.apply === false && result.undo === false) return {mode:'fixture-only', methods:['capabilities','preview'], apply:false, undo:false}
    if (request.method === 'capabilities' && exact(result, ['mode','methods','apply','undo','actions']) && result.mode === 'local-preview'
        && Array.isArray(result.methods) && result.methods.length === 2 && result.methods[0] === 'capabilities' && result.methods[1] === 'preview'
        && Array.isArray(result.actions) && (result.actions.length >= 1 && result.actions.length <= ACTIONS.length) && result.actions.every((action,index)=>action === ACTIONS[index])
        && result.apply === false && result.undo === false) return {mode:'local-preview', methods:['capabilities','preview'], actions:result.actions.slice(), apply:false, undo:false}
    if (request.method === 'preview' && exact(result, ['mode','action','status','executable']) && result.mode === 'local-preview'
        && ACTIONS.includes(result.action) && result.action === request.params.action && result.status === 'review-prepared' && result.executable === false)
        return {mode:'local-preview', action:result.action, status:'review-prepared', executable:false}
    if (request.method === 'preview' && exact(result, ['mode','action','status','executable']) && result.mode === 'fixture-only'
        && ACTIONS.includes(result.action) && result.action === request.params.action && result.status === 'preview-only' && result.executable === false)
        return {mode:'fixture-only', action:result.action, status:'preview-only', executable:false}
    return null
}
function localRequest(path, method, params) {
    return new Promise(resolve => {
        if (!validPath(path)) return resolve({error:'local_unavailable'})
        const request = {version:1, id:randomUUID().replace(/-/g,''), method, params}
        const body = Buffer.from(JSON.stringify(request), 'utf-8')
        if (body.length > MAX) return resolve({error:'invalid_request'})
        const socket = net.createConnection({path}) // Explicit local IPC, never host/port.
        let buffer = Buffer.alloc(0), finished = false
        const finish = result => {
            if (finished) return
            finished = true
            clearTimeout(timer)
            socket.destroy()
            resolve(result)
        }
        const timer = setTimeout(() => finish({error:'local_unavailable'}), 2000)
        socket.on('connect', () => socket.write(Buffer.concat([body, Buffer.from('\n')])))
        socket.on('data', bytes => {
            if (buffer.length + bytes.length > MAX + 1) return finish({error:'invalid_response'})
            buffer = Buffer.concat([buffer, bytes])
            const newline = buffer.indexOf(10)
            if (newline !== -1 && newline !== buffer.length - 1) finish({error:'invalid_response'})
        })
        socket.on('end', () => {
            if (buffer.length < 2 || buffer.at(-1) !== 10) return finish({error:'invalid_response'})
            try { finish(redactedResponse(decoded(buffer.subarray(0,-1)), request) || {error:'invalid_response'}) }
            catch (_) { finish({error:'invalid_response'}) }
        })
        socket.on('error', () => finish({error:'local_unavailable'}))
        socket.on('close', () => finish({error:'local_unavailable'}))
    })
}

function bridge(path, input, output, request = localRequest) {
    let initialized = false, ready = false, busy = false, discarded = false, pending = Buffer.alloc(0)
    const send = message => output.write(JSON.stringify(message) + '\n')
    const error = (id, code, message) => send({jsonrpc:'2.0', id, error:{code,message}})
    const respond = (id, result) => send({jsonrpc:'2.0', id, result})
    const validId = id => typeof id === 'string' && id.length <= 64 || Number.isSafeInteger(id)
    const handle = async value => {
        if (!object(value) || value.jsonrpc !== '2.0' || typeof value.method !== 'string') return error(null,-32600,'Invalid request')
        if (!Object.hasOwn(value,'id')) {
            if (value.method === 'notifications/initialized' && initialized) ready = true
            return // JSON-RPC notifications are not answered or forwarded.
        }
        if (!validId(value.id)) return error(null,-32600,'Invalid request')
        const id = value.id
        if (value.method === 'initialize') {
            if (initialized || !object(value.params) || !PROTOCOLS.includes(value.params.protocolVersion)) return error(id,-32602,'Unsupported initialization')
            initialized = true
            return respond(id,{protocolVersion:value.params.protocolVersion, capabilities:{tools:{listChanged:false}}, serverInfo:{name:'prizma-local-preview',version:'0.4.0'}})
        }
        if (!initialized || !ready) return error(id,-32002,'Initialize first')
        if (value.method === 'ping') return respond(id,{})
        if (value.method === 'tools/list') return respond(id,{tools})
        if (value.method !== 'tools/call') return error(id,-32601,'Method not found')
        const p = value.params
        if (!exact(p,['name','arguments']) || !object(p.arguments) || !['capabilities','preview'].includes(p.name)
            || p.name === 'capabilities' && !exact(p.arguments,[]) || p.name === 'preview' && !validIntent(p.arguments))
            return error(id,-32602,'Invalid tool arguments')
        if (busy) return error(id,-32000,'Local bridge busy')
        busy = true
        try {
            const result = await request(path,p.name,p.arguments)
            respond(id,{content:[{type:'text',text:JSON.stringify(result)}],isError:typeof result.error === 'string'})
        } catch (_) { respond(id,{content:[{type:'text',text:'{"error":"local_unavailable"}'}],isError:true}) }
        finally { busy = false }
    }
    // Bound raw UTF-8 bytes before decoding; discard an oversized line without buffering it.
    input.on('data', chunk => {
        const bytes = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk)
        let offset = 0
        while (offset < bytes.length) {
            const at = bytes.indexOf(10,offset)
            const end = at < 0 ? bytes.length : at
            const part = bytes.subarray(offset,end)
            if (!discarded && pending.length + part.length > MAX) { discarded = true; pending = Buffer.alloc(0) }
            else if (!discarded) pending = Buffer.concat([pending,part])
            if (at < 0) break
            if (discarded) error(null,-32700,'Oversized message')
            else {
                try { void handle(decoded(pending)) } catch (_) { error(null,-32700,'Parse error') }
            }
            discarded = false; pending = Buffer.alloc(0); offset = at + 1
        }
    })
    input.on('end', () => { if (discarded || pending.length) error(null,-32700,'Incomplete message') })
}

if (require.main === module) {
    const argv = process.argv.slice(2)
    const major = Number(process.versions.node.split('.')[0])
    if (!Number.isInteger(major) || major < 18) {
        process.stderr.write('Prizma MCP helper requires Node.js 18 or newer. Use a supported LTS runtime.\n')
        process.exitCode = 2
    } else if (argv.length === 1 && argv[0] === '--check-runtime') {
        // Packaging verification: no socket is opened and stdio transport is not started.
        process.stdout.write('Prizma MCP helper runtime ready\n')
    } else if (argv.length !== 2 || argv[0] !== '--socket' || !validPath(argv[1])) {
        process.stderr.write('Usage: prizma-local-mcp --check-runtime | --socket /explicit/local/socket\n')
        process.exitCode = 2
    } else bridge(argv[1],process.stdin,process.stdout)
}
module.exports = {bridge, localRequest, redactedResponse, validPath, MAX}
