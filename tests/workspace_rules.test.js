const {readFileSync} = require('node:fs')
const assert = require('node:assert/strict')
const vm = require('node:vm')
const path = require('node:path')
const {test} = require('node:test')
const context = vm.createContext({})
vm.runInContext(readFileSync(path.join(__dirname, '../ui/WorkspaceRules.js'), 'utf8'), context)
const {evaluate} = context

test('additional monitor can suggest one bound profile, with no automatic action', () => {
    const changed = {type: 'outputs-changed', previous: 1, next: 2}
    const state = {suggestOnSecondMonitor: true, profile: {id: 'dev', name: 'Development'}}
    const result = evaluate(changed, state)
    assert.equal(result.profileId, 'dev')
    assert.equal(result.rule, 'additional-monitor')
    assert.equal(evaluate({...changed, next: 1}, state), null)
    assert.equal(evaluate(changed, {...state, suggestOnSecondMonitor: false}), null)
    assert.equal(evaluate(changed, {...state, presentationMode: true}), null)
    assert.equal(evaluate(changed, {...state, profile: {}}), null)
})


test('monitor removal never moves anything by default; opt-in requires an active profile', () => {
    const changed = {type: 'outputs-changed', previous: 2, next: 1}
    assert.equal(evaluate(changed, {activeProfileId: 'dev'}), null)
    assert.equal(evaluate(changed, {adaptOnDisconnect: true}), null)
    const result = evaluate(changed, {adaptOnDisconnect: true, activeProfileId: 'dev'})
    assert.equal(result.rule, 'single-monitor-adapt')
    assert.equal(result.profileId, 'dev')
})

test('explicit monitor profile does not silently fall back if removed', () => {
    const event = {type: 'outputs-changed', previous: 1, next: 2}
    const state = {suggestOnSecondMonitor: true, profile: {id: 'bound'}, chosenProfileId: 'selected',
        profiles: [{id: 'selected', name: 'Selected'}]}
    assert.equal(evaluate(event, state).profileId, 'selected')
    assert.equal(evaluate(event, {...state, profiles: []}), null)
})

test('incomplete or invalid output counts never trigger an action', () => {
    const state = {suggestOnSecondMonitor: true, profile: {id: 'dev'},
        adaptOnDisconnect: true, activeProfileId: 'dev'}
    for (const [previous, next] of [[0, 2], [2, 0], [2.5, 1], [2, '1'], [-1, 2]]) {
        assert.equal(evaluate({type: 'outputs-changed', previous, next}, state), null)
    }
    assert.equal(evaluate({type: 'outputs-changed', previous: 2, next: 3}, state).rule,
        'additional-monitor')
})

test('context observations require explicit opt-in and real, actionable signals', () => {
    const baseline = {batteryEnabled:true, focusEnabled:true, gameEnabled:true, lateEnabled:true,
        batteryPercent:18, batteryState:'discharging', focusRunning:true, focusQuietEnabled:false,
        knownGame:true, gameLightEffects:false, lightTheme:true, localHour:23}
    const observed = context.contextObservations(baseline, [])
    assert.deepEqual(Object.keys(observed).filter(id=>observed[id]===true), ['low-battery','known-game','focus-quiet','late-light'])
    assert.equal(context.contextObservations({...baseline,batteryState:'unknown'},[])['low-battery'],null)
    assert.equal(context.contextObservations({...baseline,batteryState:undefined},[])['low-battery'],null)
    assert.equal(context.contextObservations({...baseline,batteryState:'charging'},[])['low-battery'],false)
    assert.equal(context.contextObservations({...baseline,batteryPercent:-1},[])['low-battery'],null)
    assert.equal(context.contextObservations({...baseline,batteryPercent:22},[])['low-battery'],false)
    assert.equal(context.contextObservations({...baseline,batteryPercent:25},['low-battery'])['low-battery'],true)
    assert.equal(context.contextObservations({...baseline,batteryPercent:26},['low-battery'])['low-battery'],false)
    assert.equal(context.contextObservations({...baseline,knownGame:null},[])['known-game'],null)
    assert.equal(context.contextObservations({...baseline,gameLightEffects:true},[])['known-game'],false)
    assert.equal(context.contextObservations({...baseline,lowEffects:true},[])['known-game'],false)
    assert.equal(context.contextObservations({...baseline,focusQuietEnabled:true},[])['focus-quiet'],false)
    assert.equal(context.contextObservations({...baseline,focusRunning:false},[])['focus-quiet'],false)
    for(const hour of [0,5,22,23]) assert.equal(context.contextObservations({...baseline,localHour:hour},[])['late-light'],true)
    for(const hour of [6,12,21]) assert.equal(context.contextObservations({...baseline,localHour:hour},[])['late-light'],false)
    assert.equal(context.contextObservations({...baseline,lightTheme:false},[])['late-light'],false)
    assert.ok(Object.values(context.contextObservations({},[])).every(value=>value===false))
})

test('context engine prioritizes one recommendation, deduplicates dismissed and preempted conditions', () => {
    const observe = (...active) => Object.fromEntries(['low-battery','known-game','focus-quiet','late-light'].map(rule=>[rule,active.includes(rule)]))
    let episode = context.contextSettle({}, observe('late-light','focus-quiet'))
    assert.equal(episode.active,'focus-quiet')
    episode = context.contextSettle(episode,observe('late-light','focus-quiet','known-game','low-battery'))
    assert.equal(episode.active,'low-battery')
    assert.ok(episode.suppressed.includes('focus-quiet'))
    const dismissed = context.contextDismiss(episode,'known-game')
    assert.equal(dismissed.active,'low-battery','wrong id cannot dismiss the active offer')
    episode = context.contextDismiss(episode,'low-battery')
    assert.equal(episode.active,'')
    assert.ok(episode.suppressed.includes('low-battery'))
    episode = context.contextSettle(episode,observe('late-light','focus-quiet','known-game','low-battery'))
    assert.equal(episode.active,'known-game')
    episode = context.contextDismiss(episode,'known-game')
    episode = context.contextSettle(episode,observe('focus-quiet','low-battery'))
    assert.equal(episode.active,'','dismissed and preempted remain suppressed during same episode')
    episode = context.contextSettle(episode,observe())
    episode = context.contextSettle(episode,observe('low-battery'))
    assert.equal(episode.active,'low-battery','only confirmed clear rearms')
})

test('privacy and unknown input suppress stale offers without rearming an ambiguous episode', () => {
    const battery = {'low-battery':true, 'known-game':false, 'focus-quiet':false, 'late-light':false}
    let episode = context.contextSettle({},battery)
    episode = context.contextBlock(episode)
    assert.equal(episode.active,'')
    assert.ok(episode.suppressed.includes('low-battery'))
    episode = context.contextSettle(episode,{...battery,'low-battery':null})
    assert.equal(episode.active,'')
    assert.ok(episode.latched.includes('low-battery'))
    episode = context.contextSettle(episode,battery)
    assert.equal(episode.active,'')
    episode = context.contextSettle(episode,{...battery,'low-battery':false})
    assert.equal(episode.latched.length,0)
    episode = context.contextSettle(episode,battery)
    assert.equal(episode.active,'low-battery')
    assert.equal(context.contextIntent('low-battery').mode,'battery')
    assert.equal(context.contextIntent('known-game').mode,'appearance')
    assert.equal(context.contextIntent('focus-quiet').mode,'focus')
    assert.equal(context.contextIntent('late-light').mode,'appearance')
    for(const bad of ['apply-layout','open-url','https://example.invalid','',null])
        assert.equal(context.contextIntent(bad),null)
})


test('only the active late-light observation offers the exact local dark theme; review expires permanently', () => {
    const observations = {"late-light":true, "low-battery":false}
    const target = context.contextAppearanceIntent('late-light',observations,false)
    assert.deepEqual(JSON.parse(JSON.stringify(target)), {id:'sade',intent:'Daha sakin'})
    for(const rule of ['low-battery','known-game','focus-quiet','apply-layout','sade','',null])
        assert.equal(context.contextAppearanceIntent(rule,observations,false),null)
    for(const condition of [false,null,undefined])
        assert.equal(context.contextAppearanceIntent('late-light',{'late-light':condition},false),null)
    assert.equal(context.contextAppearanceIntent('late-light',observations,true),null)
    const plan = {kind:'theme',candidate:{id:'sade'},contextRule:'late-light',intent:'Daha sakin',external:false,applied:false}
    assert.equal(context.contextAppearanceAllowed(plan,observations,false,false),true)
    assert.equal(context.contextAppearanceAllowed(plan,{'late-light':false},false,false),false)
    assert.equal(context.contextAppearanceAllowed(plan,{},false,false),false)
    assert.equal(context.contextAppearanceAllowed(plan,observations,true,false),false)
    assert.equal(context.contextAppearanceAllowed({...plan,contextInvalidated:true},observations,false,false),false)
    assert.equal(context.contextAppearanceAllowed({...plan,candidate:{id:'gece'}},observations,false,false),false)
    assert.equal(context.contextAppearanceAllowed({...plan,contextRule:'known-game'},observations,false,false),false)
    assert.equal(context.contextAppearanceAllowed({...plan,external:true},observations,false,false),false)
    // The explicit application makes the light-theme observation false. Undo
    // remains available from the existing matching appearance snapshot.
    assert.equal(context.contextAppearanceAllowed({...plan,applied:true},{'late-light':false},false,true),true)
    assert.equal(context.contextAppearanceAllowed({...plan,applied:true},{'late-light':false},true,true),false)
})


test('known game review enables only the existing local effects preference for the exact detected episode', () => {
    const observations = {'known-game':true, 'late-light':false}
    const state = {episode:123456, enabled:false, lowEffects:false}
    const plan = context.contextGameAppearanceIntent('known-game',observations,false,state)
    assert.deepEqual(JSON.parse(JSON.stringify(plan)), {kind:'game-light',contextRule:'known-game',intent:'Oyunda hafif görünüm',gameEpisode:123456,beforeEnabled:false,afterEnabled:true,external:false,applied:false})
    for(const rule of ['low-battery','focus-quiet','late-light','gpu','apply-layout','',null])
        assert.equal(context.contextGameAppearanceIntent(rule,observations,false,state),null)
    for(const episode of [0,-1,0.1,undefined,null,'123456',Infinity,NaN])
        assert.equal(context.contextGameAppearanceIntent('known-game',observations,false,{...state,episode}),null)
    assert.equal(context.contextGameAppearanceIntent('known-game',observations,true,state),null)
    assert.equal(context.contextGameAppearanceIntent('known-game',{},false,state),null)
    assert.equal(context.contextGameAppearanceIntent('known-game',observations,false,{...state,enabled:true}),null)
    assert.equal(context.contextGameAppearanceIntent('known-game',observations,false,{...state,lowEffects:true}),null)
    assert.equal(context.contextGameAppearanceAllowed(plan,observations,false,state,false),true)
    for(const other of [{...state,episode:123457},{...state,enabled:true},{...state,lowEffects:true},{...state,lowEffects:undefined}])
        assert.equal(context.contextGameAppearanceAllowed(plan,observations,false,other,false),false)
    assert.equal(context.contextGameAppearanceAllowed(plan,{'known-game':false},false,state,false),false)
    assert.equal(context.contextGameAppearanceAllowed(plan,observations,true,state,false),false)
    assert.equal(context.contextGameAppearanceAllowed({...plan,contextInvalidated:true},observations,false,state,false),false)
    for(const tampered of [{...plan,external:true},{...plan,contextRule:'low-battery'},{...plan,afterEnabled:false},{...plan,beforeEnabled:true}])
        assert.equal(context.contextGameAppearanceAllowed(tampered,observations,false,state,false),false)
    const applied = {...plan,applied:true}
    // The preference still exists after the game ends. Undo only restores
    // that precise applied toggle and must not change global light appearance.
    const ended = {...state,episode:0,enabled:true}
    assert.equal(context.contextGameAppearanceAllowed(applied,{},false,ended,true),true)
    assert.equal(context.contextGameAppearanceAllowed(applied,{},true,ended,true),false)
    assert.equal(context.contextGameAppearanceAllowed(applied,{},false,{...ended,enabled:false},true),false)
    assert.equal(context.contextGameAppearanceAllowed(applied,{},false,{...ended,lowEffects:true},true),false)
})


test('focus quiet context review requires one exact active countdown or stopwatch episode', () => {
    const observations = {'focus-quiet':true}
    const countdown = {deadline:10000,watchStarted:0,now:5000,enabled:false,approvals:false}
    const stopwatch = {deadline:0,watchStarted:4000,now:5000,enabled:false,approvals:true}
    const plan = context.contextFocusQuietIntent('focus-quiet',observations,false,countdown)
    assert.deepEqual(JSON.parse(JSON.stringify(plan)), {kind:'focus-quiet',contextRule:'focus-quiet',intent:'Sessiz odak',sessionKind:'countdown',sessionId:10000,beforeEnabled:false,afterEnabled:true,approvals:false,external:false,applied:false})
    const watch = context.contextFocusQuietIntent('focus-quiet',observations,false,stopwatch)
    assert.equal(watch.sessionKind,'stopwatch'); assert.equal(watch.sessionId,4000)
    for(const wrong of [{...countdown,watchStarted:4000},{...countdown,deadline:5000},{...countdown,deadline:0},{...countdown,deadline:-1},{...stopwatch,watchStarted:6000},{...stopwatch,watchStarted:'4000'},{...stopwatch,deadline:undefined},{...countdown,now:undefined},{...countdown,enabled:true},{...countdown,approvals:undefined}])
        assert.equal(context.contextFocusQuietIntent('focus-quiet',observations,false,wrong),null)
    for(const rule of ['low-battery','known-game','late-light','approve','',null])
        assert.equal(context.contextFocusQuietIntent(rule,observations,false,countdown),null)
    assert.equal(context.contextFocusQuietIntent('focus-quiet',{},false,countdown),null)
    assert.equal(context.contextFocusQuietIntent('focus-quiet',observations,true,countdown),null)
    assert.equal(context.contextFocusQuietAllowed(plan,observations,false,countdown,false),true)
    for(const other of [{...countdown,deadline:10001}, {...countdown,now:10000}, {...countdown,approvals:true}, {...countdown,enabled:true}, stopwatch])
        assert.equal(context.contextFocusQuietAllowed(plan,observations,false,other,false),false)
    assert.equal(context.contextFocusQuietAllowed(plan,{},false,countdown,false),false)
    assert.equal(context.contextFocusQuietAllowed(plan,observations,true,countdown,false),false)
    assert.equal(context.contextFocusQuietAllowed({...plan,contextInvalidated:true},observations,false,countdown,false),false)
    for(const tampered of [{...plan,external:true},{...plan,contextRule:'low-battery'},{...plan,beforeEnabled:true},{...plan,afterEnabled:false},{...plan,sessionKind:'other'}])
        assert.equal(context.contextFocusQuietAllowed(tampered,observations,false,countdown,false),false)
    assert.equal(context.contextFocusQuietAllowed(watch,observations,false,stopwatch,false),true)
    // Undo restores the exact persistent preference, not any completed session.
    const ended = {...countdown,deadline:0,enabled:true}
    assert.equal(context.contextFocusQuietAllowed({...plan,applied:true},{},false,ended,true),true)
    assert.equal(context.contextFocusQuietAllowed({...plan,applied:true},{},true,ended,true),false)
    assert.equal(context.contextFocusQuietAllowed({...plan,applied:true},{},false,{...ended,enabled:false},true),false)
})
