const assert = require('node:assert/strict')
const {test} = require('node:test')
const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const load = (file, fields) => new Function(readFileSync(resolve(__dirname, '../ui', file), 'utf8').replace('.pragma library', '') + `\nreturn {${fields}}`)()
const {terms, rank, normalize} = load('SettingsSearch.js','terms,rank,normalize')
const {settingAliases} = load('Language.js','settingAliases')
const entry = (label, section, group, supported=true) => ({label, section, group, supported, target:{}, aliases:settingAliases(label), sectionAliases:settingAliases(section), groupAliases:settingAliases(group)})

test('Turkish and English labels match across UI language, folded accents and words', () => {
    const rows = [entry('Arka plan bulanıklığı','Görünüm','Rahatlık'), entry('Text size','Appearance','Renk ve yazı'), entry('Pencere üstüne gelince alt bar gizlensin','Alt bar','Pencereler')]
    assert.equal(rank(rows,'background blur')[0].label,'Arka plan bulanıklığı')
    assert.equal(rank(rows,'yazi boyutu')[0].label,'Text size')
    assert.equal(rank(rows,'hide dock')[0].label,'Pencere üstüne gelince alt bar gizlensin')
    assert.equal(normalize('SAĞLIK  IŞIK  İNCE'),'saglik isik ince')
})
test('only supported translated metadata is searchable; no values or paths', () => {
    const hidden = entry('Arka plan bulanıklığı','Görünüm','Rahatlık',false)
    const record = {...entry('Kayıt klasörü','Yakalama','Ekran kaydı'), value:'/home/private/secret', hint:'private-secret'}
    const unknown = entry('/home/private/secret','Yakalama','Ekran kaydı')
    assert.deepEqual(rank([hidden,record,unknown],'blur'),[])
    assert.deepEqual(rank([hidden,record,unknown],'private-secret'),[])
    assert.equal(rank([record],'recording folder').length,1)
    assert.ok(!('value' in rank([record],'recording folder')[0]))
    assert.ok(!('hint' in rank([record],'recording folder')[0]))
    assert.deepEqual(rank([record],'a'.repeat(121)),[])
})
test('exact labels win over section words, results bounded, stable and no mutation', () => {
    const exact = entry('Dil','Genel','Temel')
    const nearby = entry('Yazı boyutu','Genel','Dil')
    const rows = [nearby,exact,...Array.from({length:50},()=>entry('Yazı boyutu','Görünüm','Renk ve yazı'))]
    assert.equal(rank(rows,'dil')[0].target,exact.target)
    assert.equal(rank(rows,'yazi').length,32)
    assert.equal(rows[0],nearby)
    assert.deepEqual(terms(' \n  '),[])
})
