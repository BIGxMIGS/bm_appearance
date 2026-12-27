const assert=require('node:assert/strict');
const fs=require('node:fs');
const source=fs.readFileSync('ui/app.js','utf8');
const presets=require('../shared/npc_models.json');
const catalogue=require('../shared/wardrobe.json');
function part(a,b){
    const start=source.indexOf(a),end=source.indexOf(b,start);
    assert(start>=0&&end>start,a);
    return source.slice(start,end);
}
// Exercise the shipped choice and query filters, without mounting the in-game UI.
const search=Function('presets','catalogue','category','group','targetPreset','query',[
    part('const onePieceGroups=', 'const values ='),
    'const model=id=>presets.find(p=>p.id===id),rules={disabled:{}},unavailableCosmetics={},portraits={};',
    'const BM={show:()=>true,inArea:()=>true},$=()=>({value:""}),style="",shade="",models=category==="Appearance";',
    'const clothingInfo=()=>({tag:"",prefix:""});',
    part('const allowed =','\n'),
    part('const retiredPreset=', 'const icons ='),
    part('function matchesPed(', '// Sheet coordinates'),
    'const choices=listChoices();',
    part('const terms=query.split(', '// Keep photo matches'),
    'return available;'
].join('\n'));
for(const [group,sex,other] of [['Men',1,'Women'],['Women',2,'Men']]){
    const ped=presets.find(p=>p.group===group),opposite=presets.find(p=>p.group===other);
    const clothes=q=>search(presets,catalogue,'Clothing','Shirts',ped.id,q);
    const models=q=>search(presets,catalogue,'Appearance',group,opposite.id,q);
    const matches=clothes('247 big chug');
    assert(matches.some(i=>i.sex===sex));
    assert(matches.every(i=>i.sex===sex));
    const excluded=catalogue.find(i=>i.group==='Shirts'&&i.sex!==sex&&i.sex);
    assert.equal(clothes(excluded.id.toLowerCase()).length,0);
    for(const category of ['Clothing','Accessories','Details','Hair & style']){
        const items=search(presets,catalogue,category,'',ped.id,'a');
        assert(items.length>0 && items.every(i=>!i.sex||i.sex===sex),category);
    }
    assert.equal(models(opposite.id).length,0);
    assert.equal(models(ped.id)[0].id,ped.id);
    const found=models('npc');
    assert(found.length>0 && found.every(i=>i.group===group));
    console.log(group, found.length, 'ped matches and clothing search passed');
}
