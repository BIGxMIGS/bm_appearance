const fs=require('node:fs'),assert=require('node:assert/strict');
const source=fs.readFileSync(process.argv[2]||'ui/app.js','utf8');
const body=source.slice(source.indexOf('function tryItem(item)'),source.indexOf('    if(!underwearRemovable&&underwearGroups'));
const select=Function('state','with(state){'+body+'}return tryItem}') ;
(async()=>{
    let calls=0,notice;
    const state={busy:true,comparison:false,locked:()=>false,rules:{},bodyReady:true,bodyOf:()=>[],options:{debug:true},
        targetPreset:'old',run:fn=>fn(),showCreatorHint:m=>notice=m,$:()=>({textContent:'Game declined'}),
        changeLook:async()=>{calls++;return false}};
    const click=()=>select(state)({id:'new',model:'test',label:'Test'});
    await click();assert.match(notice,/still running/);
    state.busy=false;state.rules.retail={};await click();assert.match(notice,/shop/);
    state.rules={};state.comparison=true;await click();assert.match(notice,/comparison/);
    state.comparison=false;state.locked=()=>true;await click();assert.match(notice,/disabled/);
    assert.equal(calls,0);
    state.locked=()=>false;await click();assert.equal(calls,1);assert.match(notice,/Game declined/);
    state.changeLook=async()=>true;await click();assert.match(notice,/Preview ready/);
    console.log('Model preview feedback passed');
})().catch(e=>{console.error(e);process.exitCode=1});
