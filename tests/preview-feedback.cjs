const fs=require('node:fs'),assert=require('node:assert/strict');
const source=fs.readFileSync(process.argv[2]||'ui/app.js','utf8');
const body=source.slice(source.indexOf('function tryItem(item)'),source.indexOf('    if(!underwearRemovable&&underwearGroups'));
const select=Function('state','with(state){'+body+'}return tryItem}') ;
(async()=>{
    assert.doesNotMatch(source,/request\(['"](?:saveBody|saveOutfit|cancelOutfit)['"]/);
    const preview=source.slice(source.indexOf('async function previewPreset('),source.indexOf('async function openEditor('));
    let covered=false;
    const ui={wardrobeUnavailable:null,wear:{},previewed:null,targetPreset:null,frame:'body',setPreviewCover:value=>covered=value,
        renderStudio:()=>{},$:()=>({}),body:[],bodyControls:null,scene:async()=>{throw Error('offline')}};
    const invoke=Function('ui','with(ui){'+preview+';return previewPreset}')(ui);
    assert.equal((await invoke('bad',{})).ok,false);
    assert.equal(covered,false);
    ui.scene=async()=>({ok:true});
    assert.equal((await invoke('next',{})).ok,true);
    assert.equal(ui.previewed,'next');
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
    notice=null;state.changeLook=async()=>true;await click();assert.equal(notice,null);
    console.log('Model preview feedback passed');
})().catch(e=>{console.error(e);process.exitCode=1});
