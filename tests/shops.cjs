const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');
function lua(x){
 if(x===null)return 'nil';
 if(Array.isArray(x))return '{'+x.map(lua).join(',')+'}';
 if(typeof x==='object')return '{'+Object.entries(x).map(([k,v])=>'['+lua(k)+']='+lua(v)).join(',')+'}';
 return JSON.stringify(x);
}
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'bm-')),file=path.join(tmp,'shops.lua');
const inventory=require('../shared/wardrobe.json').map(({id,sex,label,group,uniform})=>({id,sex,label,group,uniform:uniform||false}));
const test=`
dofile('config.lua')
assert(BMConfig.debug==nil)
local stock,commands,kvp,events={},{},{},{}
function GetCurrentResourceName() return 'bm_appearance' end
function LoadResourceFile(_,name)return files[name] end
json={decode=function(x)if x=='{}' then return {} else return x end end,encode=function(x)return x end}
function GetResourceKvpString(k)return kvp[k] end
function SetResourceKvp(k,v)kvp[k]=v end
function RegisterCommand(k)commands[k]=true end
function RegisterNetEvent(k)events[k]=true end
function RegisterNUICallback()end
function CreateThread()end
function AddEventHandler()end
function GetPlayerRoutingBucket()return 0 end
function GetPlayerPed()return 1 end
local pos
function GetEntityCoords()return pos end
for _,i in ipairs(catalogue) do if BMConfig.clothing[i.id] then stock[i.id]=i end end
dofile('shared/shops.lua')
dofile('server/shops.lua')
dofile('client/shops.lua')
assert(commands.bmUseDesk and not commands.bmdesk and not commands.bmsurvey and not commands.bmcheck and not commands.bmpoint and not commands.bmSurveyNext and not events['bm_appearance:surveyAction'])
local S=BMStores
for n,site in ipairs(S.sites) do
 pos=assert(BMConfig.retail.desks[site.id],site.id)
 assert(pos==files['shared/desks.json'][site.id],site.id)
 local row={account_id=1,citizen_id=n,preset='test',wear={}}
 local offer,s,r=S.offer(1,row,stock,false)
 assert(offer and s==site and not offer.room,site.id)
 local id,price=next(offer.prices)
 assert(id and price>0,site.id)
 local grant={offer=offer,site=s.id,point=r}
 local model={group=stock[id].sex==2 and 'Women' or 'Men'}
 local function buy()return S.buy(1,row,grant,id,stock,model,{disabled={}}) end
 local result=buy()
 assert(result and result.ok and result.charged==price and buy().charged==0,site.id)
 local room=S.offer(1,row,stock,true)
 assert(room.room and room.owned[id] and S.set(1,row,'My outfit',false).ok)
 pos={x=0,y=0,z=-2000}
 assert(not buy())
end
-- Simulate an upgrade with local configuration and one saved in-game edit.
local a,b,c=S.sites[1].id,S.sites[2].id,S.sites[3].id
local configured,saved={x=10,y=11,z=12},{x=20,y=21,z=22}
BMConfig.retail.desks={[a]=configured,[b]=configured}
kvp.bm_test_desks_v2={[a]=saved}
dofile('shared/shops.lua')
dofile('server/shops.lua')
assert(BMConfig.retail.desks[a]==saved and BMConfig.retail.desks[b]==configured)
assert(BMConfig.retail.desks[c]==files['shared/desks.json'][c])
BMConfig.debug=true
dofile('server/shops.lua')
dofile('client/shops.lua')
assert(not commands.bmsurvey and not commands.bmcheck and not commands.bmpoint and not commands.bmdesk)
print(#S.sites,'shop counters, purchases, repeat orders, ownership, outfits, distance and debug controls passed')
`;
try{
 const files=Object.fromEntries(['branches','desks','retail','compatibility'].map(k=>['shared/'+k+'.json',require('../shared/'+k+'.json')]));
 fs.writeFileSync(file,'files='+lua(files)+'\ncatalogue='+lua(inventory)+'\n'+test);
 cp.execFileSync(process.argv[2]||'lua',[file],{stdio:'inherit'});
}finally{fs.unlinkSync(file);fs.rmdirSync(tmp)}
