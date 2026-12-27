const {readFileSync} = require('node:fs')
const {resolve: path} = require('node:path')
const {test} = require('node:test')
const assert = require('node:assert/strict')
const load = (filename, fields, readings) => new Function('DockReadings',readFileSync(path(__dirname, '../ui', filename), 'utf8').replace('.pragma library', '').replace('.import "DockReadings.js" as DockReadings','') + `\nreturn {${fields}}`)(readings)
const readings = load('DockReadings.js','groupOrder,validGroupOrder,clockSideOrder')
const {resolve, vocabulary, stable, matches, allowed, resolveToday, todayVocabulary, todayAllowed, resolveDock, prepareDockPlan, dockAllowed} = load('AppearanceIntent.js', 'resolve,vocabulary,stable,matches,allowed,resolveToday,todayVocabulary,todayAllowed,resolveDock,prepareDockPlan,dockAllowed',readings)
const {list} = load('Themes.js', 'list')

test('whole TR/EN phrases map to four distinct existing built-in themes', () => {
    const pairs = [[' DAHA SICAK YAP! ', 'aksam'], ['make it feel warmer', 'aksam'],
        ['daha karanlık yap', 'tayf'], ['make it darker', 'tayf'], ['daha sakin yap', 'sade'],
        ['make it feel calmer', 'sade'], ['daha aydınlık yap', 'inci'], ['make it brighter', 'inci']]
    for (const [phrase, id] of pairs) assert.equal(resolve(phrase).id, id)
    assert.equal(new Set(vocabulary.map(x => x.id)).size, 4)
    for (const entry of vocabulary) assert.ok(list.some(theme => theme.id === entry.id))
})
test('unknown, compound, shell-like and oversized text never becomes an appearance intent', () => {
    for (const phrase of ['', null, 'make it', 'make it warmer and delete files', 'warmer; echo hi',
        'warmer\n', 'please make it warmer', 'rm -rf /', 'a'.repeat(81), 'make it feel warmer colder'])
        assert.equal(resolve(phrase), null)
})
test('review and undo are allowed only against their unchanged snapshots', () => {
    const current = {look: {base: 'klasik', values: {glowStrength: 0, shadowStrength: 30}, icons: {tab: 'line'}}, themeIcons: true}
    const plan = {applied: false, signature: stable(current)}
    const reordered = {themeIcons: true, look: {icons: {tab: 'line'}, values: {shadowStrength: 30, glowStrength: 0}, base: 'klasik'}}
    assert.ok(matches(plan.signature, reordered))
    assert.ok(allowed(plan, current, false, false, false))
    assert.ok(!allowed({...plan, external:true, invalidated:true}, current, false, false, false))
    assert.ok(!allowed(plan, current, true, false, false))
    assert.ok(!allowed(plan, current, false, true, false))
    assert.ok(!allowed(plan, current, false, false, true))
    const changed = {...current, themeIcons: false}
    assert.ok(!allowed(plan, changed, false, false, false))
    const previewed = {applied: true, signature: stable(changed)}
    assert.ok(allowed(previewed, changed, false, false, true))
    assert.ok(!allowed(previewed, current, false, false, true))
    assert.ok(!allowed(null, current, false, false, false))
})


test('Today uses exact separate TR/EN placement phrases, not theme or external vocabulary', () => {
    const pairs = [[' GÜNÜMÜ SAĞA EKLE! ', 'right'], ['günümü sola ekle', 'left'], ['günümü kapat', 'off'],
        ['add today to the right', 'right'], ['add today to the left', 'left'], ['turn off today', 'off']]
    for (const [phrase, side] of pairs) {
        assert.equal(resolveToday(phrase).side, side)
        assert.equal(resolve(phrase), null)
    }
    assert.deepEqual(todayVocabulary.map(entry=>entry.side).sort(), ['left','off','right'])
    for (const phrase of ['please add today to the right', 'add today to the right and delete files', 'today right',
        'günümü sağa ekle; rm', 'günümü sola ekle\n', 'a'.repeat(81), null, 'make it warmer'])
        assert.equal(resolveToday(phrase), null)
    assert.equal(vocabulary.length, 4)
})

test('Today plans require local valid destinations, unchanged side and explicit apply/undo', () => {
    const before = {side:'off'}, after = {side:'right'}
    const plan = {kind:'today', external:false, applied:false, beforeSide:'off', side:'right',
        intent:resolveToday('günümü sağa ekle').intent, signature:stable(before)}
    assert.ok(todayAllowed(plan,before,false,false))
    assert.ok(!todayAllowed(plan,after,false,false))
    assert.ok(!todayAllowed(plan,before,true,false))
    assert.ok(!todayAllowed({...plan,external:true},before,false,false))
    assert.ok(todayAllowed({...plan,external:true},before,false,false,true))
    assert.ok(!todayAllowed({...plan,external:true,invalidated:true},before,false,false,true))
    assert.ok(!todayAllowed({...plan,external:true},before,true,false,true))
    assert.ok(!todayAllowed({...plan,side:'anything'},before,false,false))
    assert.ok(!todayAllowed({...plan,beforeSide:'left'},before,false,false))
    assert.ok(!todayAllowed({...plan,beforeSide:'right',signature:stable(after)},after,false,false))
    const applied = {...plan, applied:true, signature:stable(after)}
    assert.ok(todayAllowed(applied,after,false,true))
    assert.ok(!todayAllowed(applied,before,false,true))
    assert.ok(!todayAllowed(applied,after,true,true))
})

test('dock clock moves only across the apps group, preserving all other order',()=>{
    const before = {groupOrder:'',legacySide:'right',localStore:'fixture'}
    for (const phrase of ["Saat dock'ta sola", 'Dock saatini sola taşı', 'Move dock clock left']) assert.equal(resolveDock(phrase).side,'left')
    for (const phrase of ['Dock saatini sağa taşı','move dock clock right']) assert.equal(resolveDock(phrase).side,'right')
    for (const phrase of ['clock left','move dock clock left and open app','move dock clock left on DP-3','move dock clock left; rm','dock saatini sola taşı\n']) assert.equal(resolveDock(phrase),null)
    const plan=prepareDockPlan(resolveDock('move dock clock left'),before)
    assert.deepEqual(plan.beforeOrder,['apps','status','tray','clock'])
    assert.equal(plan.afterGroupOrder,'clock,apps,status,tray')
    assert.ok(dockAllowed(plan,before,false,false))
    assert.equal(prepareDockPlan(resolveDock('move dock clock right'),before),null)
    assert.equal(prepareDockPlan(resolveDock('move dock clock left'),{...before,groupOrder:'invalid'}),null)
    const legacyLeft={...before,legacySide:'left'}
    const right=prepareDockPlan(resolveDock('move dock clock right'),legacyLeft)
    assert.equal(right.afterGroupOrder,'status,tray,apps,clock')
    assert.equal(readings.clockSideOrder('tray,apps,clock,status','right','left'),'tray,clock,apps,status')
    assert.equal(readings.clockSideOrder('tray,clock,apps,status','right','left'),null)
    const current={...before,groupOrder:plan.afterGroupOrder}
    const applied={...plan,applied:true,signature:stable(current)}
    assert.ok(dockAllowed(applied,current,false,true))
    assert.ok(!dockAllowed(plan,{...before,localStore:'changed'},false,false))
    assert.ok(!dockAllowed(plan,before,true,false))
    assert.ok(!dockAllowed({...plan,external:true},before,false,false))
    assert.ok(!dockAllowed({...plan,afterGroupOrder:'tray,clock,apps,status'},before,false,false))
    assert.ok(!dockAllowed(applied,{...current,legacySide:'left'},false,true))
})

test('external dock clock review is time-bound, exact and requires local gate',()=>{
    const current={groupOrder:'',legacySide:'right',localStore:''}
    const plan=prepareDockPlan(resolveDock('move dock clock left'),current,true,1000)
    assert.equal(plan.external,true)
    assert.ok(dockAllowed(plan,current,false,false,true,1000))
    assert.ok(!dockAllowed(plan,current,false,false,false,1000))
    assert.ok(!dockAllowed(plan,current,false,false,true,999))
    assert.ok(dockAllowed(plan,current,false,false,true,60999))
    assert.ok(!dockAllowed(plan,current,false,false,true,61000))
    assert.ok(!dockAllowed({...plan,invalidated:true},current,false,false,true,1020))
    assert.ok(!dockAllowed(plan,{...current,localStore:'changed'},false,false,true,1020))
    const after={...current,groupOrder:plan.afterGroupOrder}
    const applied={...plan,applied:true,signature:stable(after)}
    assert.ok(dockAllowed(applied,after,false,true,true,70000))
    assert.ok(!dockAllowed(applied,after,false,true,false,70000))
})
