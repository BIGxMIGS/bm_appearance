dofile('config.lua')
dofile('shared/wear_slots.lua')
dofile('shared/outfit.lua')
local preset=BMConfig.presets[1]
local doc={bm_ped=preset.id,wear={}}
local saved={model=preset.model,v=2,items={}}
for _,slot in ipairs({'378AD10C','EA24B45E','3817131D','44925BFD','2B7F9BC8','B7174333'}) do
    table.insert(saved.items,{c=slot,h=slot,v='00000000'})
end
assert(BMOutfit.save(doc,saved,preset))
local revision=1
local events,public={},{}
function RegisterNetEvent(k,f)events[k]=f end
function AddEventHandler()end
function CreateThread()end
function RegisterCommand()end
function exports(k,f) public[k]=f end
function GetPlayers()return {9} end
source=9
local bucket=0
function GetPlayerRoutingBucket() return bucket end
function SetPlayerRoutingBucket(_,b)bucket=b end
function GetPlayerIdentifierByType()return 'test' end
function GetResourceKvpString()end
function TriggerEvent()end
local reply
function TriggerClientEvent(k,_,_,r)if k=='bm_appearance:characterResponse' then reply=r end end
BMStores={}
BMConfig.loadWardrobe=function()return {} end
BMConfig.find=function(list,id) for _,v in ipairs(list) do if v.id==id then return v end end end
json={decode=function(k) if k=='saved' then return doc end return {disabled={},editing=true,defaults={}} end,encode=function(x)return x end}
local selections=0
function VimpDbQuery(sql,args)
    if sql:find('SELECT a.id',1,true) then
        return {{account_id=10,slot=2,citizen_id=101,first_name='Test',last_name='Player',revision=revision,appearance='saved',archived=0}}
    end
    if sql:find('UPDATE creator_accounts',1,true) then
        assert(args[1]==2 and args[2]=='test' and args[3]==10 and args[4]==2 and args[5]==2 and args[6]==revision)
        selections=selections+1
        return {{id=10}}
    end
    assert(sql:find('CREATE TABLE',1,true))
end
dofile('server/main.lua')
local function call(action,ticket,o)
    reply=nil
    events['bm_appearance:characterRequest'](1,{slot=2,action=action,destination=BMConfig.spawns[1].id,ticket=ticket,outfit=o})
    return assert(reply)
end
local files={}
function GetCurrentResourceName()return 'bm_appearance' end
function LoadResourceFile(_,k)return files[k] end
function SaveResourceFile(_,k,v)files[k]=v return true end
local log='logs/appearance.log'
files[log]=string.rep('x',262140)
local report=events['bm_appearance:fault']
report('wall','invalid\nplayer','1B3E549C','F767B83D','D0E9DCBF','component')
assert(#files['logs/appearance.previous.log']==262140)
assert(files[log]:find('stage=wall model=- slot=1B3E549C item=F767B83D variant=D0E9DCBF reason=component',1,true))
local first=files[log]
report('editor','invalid','-','-','-','restore')
assert(first==files[log])
print('Server log filtering, rotation and throttling passed')
local request=call('prepare')
assert(request.ok and request.outfit,request.error)
assert(not call('enter',request.ticket+1,saved).ok)
assert(not call('enter',request.ticket,nil).ok)
local partial={model=preset.model,v=2,items={table.unpack(saved.items,1,5)}}
assert(not call('enter',request.ticket,partial).ok)
revision=2
assert(not call('enter',request.ticket,saved).ok)
assert(selections==0 and bucket~=0 and not public.GetSelectedCharacter(9))
request=call('prepare')
local accepted=call('enter',request.ticket,saved)
assert(accepted.ok,accepted.error)
assert(bucket==0 and selections==1 and accepted.entered.citizen_id==101)
assert(call('enter',request.ticket,saved).ok and selections==1)
print('Session isolation, stale revision, partial outfit refusal and idempotent entry passed')
