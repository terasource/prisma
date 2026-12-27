#!/usr/bin/env node
// Offline developer utility. Validates a single JSON command; never sends it.
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.join(__dirname,'../ui/AgentCommandPolicy.js'),'utf8').replace('.pragma library','')
const {parseRequest,maxRequest} = Function(source+'\nreturn {parseRequest,maxRequest};')()
const input = process.argv[2]
if (process.argv.length !== 3) { console.error('Usage: node scripts/validate-agent-command.js <local-json-file|->'); process.exit(2) }
let fd
try {
    fd = input === '-' ? 0 : fs.openSync(input, fs.constants.O_RDONLY | (fs.constants.O_NOFOLLOW ?? 0) | (fs.constants.O_NONBLOCK ?? 0))
    if (fd !== 0 && !fs.fstatSync(fd).isFile()) throw new Error('not a regular file')
    const data = Buffer.alloc(maxRequest+1)
    let length=0
    while (length < data.length) {
        const read = fs.readSync(fd,data,length,data.length-length,null)
        if (!read) break
        length += read
    }
    if (length > maxRequest) throw new Error('request too large')
    const request = parseRequest(new TextDecoder('utf-8',{fatal:true}).decode(data.subarray(0,length)))
    if (!request) { console.error('Invalid command'); process.exitCode=1 }
    else console.log('Valid '+request.method+(request.method==='preview'?' · '+request.params.action:'')+' (offline validation only; no command sent)')
} catch (_) { console.error('Cannot read a bounded local JSON request'); process.exitCode=1 }
finally { if (fd !== undefined && fd !== 0) fs.closeSync(fd) }
