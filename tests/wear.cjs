const fs=require('fs'),assert=require('node:assert/strict');
const app=fs.readFileSync('ui/app.js','utf8'),retail=fs.readFileSync('ui/retail.js','utf8');
const shirts=require('../shared/wardrobe.json').filter(x=>x.sex===1&&x.label.startsWith('Cuban Shirt · '));
const nodes={}, $=k=>nodes[k]??={style:{}};
let choice,task;
const state={$,shop:()=>null,locked:()=>false,comparison:false,busy:false,previewed:'a',targetPreset:'a',
    fitFocus:null,group:'Shirts',wear:{Shirts:shirts[0].id},nativeStyles:{},body:[],piece:id=>shirts.find(i=>i.id===id),
    run:fn=>task=fn(),snapshot:()=>({wear:state.wear,styles:state.nativeStyles}),
    changeLook:async(...args)=>{state.nativeStyles=args[5].styles;return true},tryItem:i=>choice=i};
const src=retail.slice(retail.indexOf('const shirtFamilies'),retail.indexOf('const retailOpen'))+
    app.slice(app.indexOf('function textureKey'),app.indexOf('// Native select'))+
    app.slice(app.indexOf('function textureStyles'),app.indexOf('async function previewPreset'));
const api=Function('state','with(state){'+src+';return {textureGroups,texturePicker,textureStyles,wearStyle,wearOptions}}')(state);
state.BM={...api,caption:i=>i.label};
function render(){api.texturePicker(api.textureGroups(shirts),shirts)}
(async()=>{
    const gold=require('../shared/wardrobe.json').find(x=>x.id==='F767B83D');
    assert.deepEqual(api.wearOptions(gold),['44E21C90','D0E9DCBF','F656C40F']);
    assert.equal(api.textureStyles({}, {Shirts:gold.id},{}).s1B3E549CF767B83D,'D0E9DCBF');
    render();
    assert.equal($('wearStyleLine').hidden,false);
    $('wearPrev').onclick();await task;render();
    assert.equal($('wearStyleIndex').textContent,'3 / 3');
    $('texturePrev').onclick();assert.equal(choice,shirts.at(-1));
    state.nativeStyles=api.textureStyles(state.wear,{Shirts:choice.id},state.nativeStyles);
    state.wear.Shirts=choice.id;render();
    assert.equal($('wearStyleIndex').textContent,'3 / 3');
    $('textureNext').onclick();assert.equal(choice,shirts[0]);
    $('wearNext').onclick();await task;render();
    assert.equal($('wearStyleIndex').textContent,'1 / 3');
    console.log('Wear and texture wrap plus Cuban Shirt style carry passed');
})().catch(e=>{console.error(e);process.exitCode=1});
