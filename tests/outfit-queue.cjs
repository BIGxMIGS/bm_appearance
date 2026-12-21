const fs=require('node:fs'),assert=require('node:assert/strict');
const source=fs.readFileSync('ui/app.js','utf8');
const app=source.slice(source.indexOf('const pendingPieces='),source.indexOf('async function previewDefault'));
const queue=Function('env','with(env){'+app+';return tryItem}');
(async()=>{
    let task;
    const entries=Array.from({length:10},(_,i)=>({slot:['top','Shorts','Shoes','Hats','outer'][i%5],id:'item'+i}));
    const calls=[];
    const env={
        busy:false,fastLoad:true,wear:{},body:[],targetPreset:'a',comparison:false,locked:()=>false,
        piece:id=>entries.find(x=>x.id===id),rules:{},underwearRemovable:true,
        $:()=>({classList:{add(){},remove(){}},querySelectorAll:()=>[]}),
        BM:{focus:async()=>{}},run:fn=>{env.busy=true;task=fn().finally(()=>env.busy=false)},
        changeLook:async(id,next,track,body,last,restore,compare,order)=>{calls.push(order);env.wear=next;return true}
    };
    const click=queue(env);
    entries.forEach(click);
    await task;
    assert.deepEqual(calls,[['item5','item6','item7','item8','item9']]);
    assert.deepEqual(env.wear,{top:'item5',Shorts:'item6',Shoes:'item7',Hats:'item8',outer:'item9'});
    const items=require('../shared/wardrobe.json');
    env.piece=id=>items.find(i=>i.id===id);
    const next=Function('env','with(env){'+app+';return nextWear}')(env);
    const suit=items.find(i=>i.group==='One-pieces');
    const look={Dresses:suit.id,Shoes:'18F4A81F',Watches:'watch'};
    const empty=next(suit,look);
    assert(!empty.Dresses&&empty['off:596DBAB8']==='off');
    for(const item of items.filter(i=>['Tank','top','Shirts','bottom','Skirts','Shorts','Hoodies','Vests','Sweatshirts'].includes(i.slot))){
        const changed=next(item,look);
        assert(!changed.Dresses&&changed[item.slot]===item.id&&changed['off:596DBAB8']==='off');
        const dressed=next(suit,changed);
        assert(!dressed[item.slot]&&dressed.Dresses===suit.id&&dressed.Shoes===look.Shoes&&dressed.Watches===look.Watches);
    }
    for(const sex of [1,2]){
        const get=g=>items.find(i=>(!i.sex||i.sex===sex)&&!i.uniform&&(g==='Tank'?i.slot==='Tank':i.group===g&&i.slot!=='Tank'));
        const groups=[['Tank'],['Tops','Shirts'],['Hoodies','Sweatshirts'],['Jackets','Vests'],['Briefs'],['Leggings'],['Shorts','Trousers',...(sex===2?['Skirts']:[])],['Socks'],['Shoes'],...(sex===2?[['Bras']]:[])];
        const full=sex===2?['Dresses','Mini dresses','One-pieces']:['One-pieces'];
        const names=[...groups.flat(),...full].filter(get);
        const spans=(x,y)=>full.includes(x)&&(full.includes(y)||[0,1,2,6].some(n=>groups[n].includes(y))||(x==='One-pieces'&&y==='Vests'));
        for(const a of names)for(const b of names){
            if(a===b)continue;
            const x=get(a),y=get(b);
            assert(x&&y,a+'/'+b);
            const result=next(y,{[x.slot]:x.id});
            const clash=groups.some(g=>g.includes(a)&&g.includes(b))||spans(a,b)||spans(b,a);
            assert.equal(result[y.slot],y.id);
            assert.equal(result[x.slot]===x.id,!clash,[sex,a,b].join('/'));
        }
        const available=groups.filter(g=>get(g[0]));
        const outfit=available.reduce((look,g)=>next(get(g[0]),look),{});
        for(const g of available)assert.equal(outfit[get(g[0]).slot],get(g[0]).id);
    }
    console.log('Both catalogues, all ordered clothing group pairs and independent layers passed');
    console.log('One-piece toggle and separates passed');
    console.log('Ten rapid clicks coalesced to five final selections');
})().catch(e=>{console.error(e);process.exitCode=1});
