// Run with node tests/outfit-menu.cjs [lua-runner] from bm_appearance.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {execFileSync}=require('node:child_process');
const temp=fs.mkdtempSync(path.join(os.tmpdir(),'bm3-outfit-'));
const runner=path.join(temp,'menu.lua');
try{
    const fields=['id','group','slot','sex','layer','nativeSlot','uniformVariant'];
    const rows=require('../shared/wardrobe.json').map(item=>{
        const props=fields.filter(k=>item[k]!=null).map(k=>k+'='+JSON.stringify(item[k]));
        return '{'+props.join(',')+'}';
    });
    fs.writeFileSync(runner,"testWardrobe={\n"+rows.join(',\n')+"\n}\ndofile('tests/outfit.lua')\n");
    execFileSync(process.argv[2]||'lua',[runner],{stdio:'inherit'});
}finally{
    fs.rmSync(runner,{force:true});
    fs.rmdirSync(temp);
}
