#!/usr/bin/env node
'use strict'
const fs = require('node:fs')
const path = require('node:path')
const root = path.resolve(__dirname, '..')
// Execute only the trusted validator shipped with Prizma, never the JSON pack.
const source = fs.readFileSync(path.join(root, 'ui', 'ThemePacks.js'), 'utf8').replace('.pragma library', '')
const { parse, maxCode } = new Function(source + '\nreturn {parse,maxCode}')()
const args = process.argv.slice(2)
const files = args.length === 1 && args[0] === '--all'
    ? fs.readdirSync(path.join(root,'examples','themes')).filter(name => name.endsWith('.prizmatheme') || name.endsWith('.json')).sort().map(name => path.join(root,'examples','themes',name))
    : args
if (!files.length || files.length > 100) {
    console.error('Usage: node scripts/validate-theme-pack.js <theme.prizmatheme> [more files] | --all')
    process.exitCode = 2
} else {
    const ids = new Set()
    let failed = false
    for (const filename of files) {
        try {
            const info = fs.lstatSync(filename)
            if (!info.isFile() || info.isSymbolicLink() || info.size > maxCode || !/\.(?:prizmatheme|json)$/i.test(filename)) throw new Error('invalid file type or size')
            const pack = parse(fs.readFileSync(filename,'utf8').trim())
            if (!pack) throw new Error('invalid pack: schema, metadata, safe tokens or contrast')
            if (ids.has(pack.theme.id)) throw new Error('invalid duplicate theme ID')
            ids.add(pack.theme.id)
            console.log('OK ' + pack.theme.id + ' · ' + pack.theme.name)
        } catch (error) {
            failed = true
            console.error('Invalid theme pack (' + path.basename(filename) + '): ' + error.message)
        }
    }
    if (failed) process.exitCode = 1
}
