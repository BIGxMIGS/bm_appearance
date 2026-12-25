-- Exercise the actual NUI entry callback through a player model change.
dofile('config.lua')
dofile('shared/wear_slots.lua')
dofile('shared/outfit.lua')
function RegisterCommand()end
dofile('client/outfit.lua')
BMConfig.fastLoad=false
local callbacks,model,time,placed={},1,0,0
local preset={id='test',group='Men',model='0x12345678'}
BMConfig.presets={preset,{id='man-casual',group='Men',model='0x87654321'}}
BMConfig.find=function(list,id) for _,v in ipairs(list) do if v.id==id then return v end end end
BMConfig.loadWardrobe=function()return {{id='11111111',slot='top',group='Tops'}} end
local function noop()end
BMConfig.installInventory=noop
BMStores={}
assert(not BMConfig.npcPieces and not BMConfig.travelBag and not BMStores.startTravel)
RegisterNetEvent,RegisterCommand,AddEventHandler,CreateThread=noop,noop,noop,noop
function RegisterNUICallback(name,fn)callbacks[name]=fn end
function GetGameTimer()return time end
function Wait(ms)time=time+ms end
function PlayerPedId()return 42 end
function PlayerId()return 1 end
function GetEntityModel()return model end
function DoesEntityExist()return true end
function IsPedInAnyVehicle()return false end
function IsModelAPed()return true end
local changes={}
function SetPlayerModel(_,id)model=tonumber(id) changes[#changes+1]=model return true end
function GetPlayerModelChangeState()return 2 end
function vector3(x,y,z)return {x=x,y=y,z=z} end
FreezeEntityPosition,SetEntityInvincible,SetFocusPosAndVel,ClearFocus=noop,noop,noop,noop
RequestCollisionAtCoord,SetEntityHeading=noop,noop
function SetEntityCoordsNoOffset()placed=placed+1 end
function HasCollisionLoadedAroundEntity()return true end
local rows={}
for _,slot in ipairs({0x378AD10C,0xEA24B45E,0x3817131D,0x44925BFD}) do
    rows[#rows+1]={hash=slot,category=slot,variant=0}
end
local wear={top='11111111'}
rows[5]={hash=0x11111111,category=0xB7174333,variant=0x44E21C90}
function GetPlayerOutfit()return rows end
GetPlayerOutfitNow=GetPlayerOutfit
Citizen={InvokeNative=function(_,hash) for _,r in ipairs(rows) do if r.hash==hash then return r.category end end end}
local writes=0
function SetPlayerOutfitPiece()writes=writes+1 return false end
local file=assert(io.open('client/main.lua','r'))
local source=file:read('a')
file:close()
-- The selector is already open when the browser asks to stage.
local harness=[[
return function(look,ticket)
    pending=nil
    inEntry,opened,currentLook,activeTicket=false,false,look,ticket
    if ticket then reader.checkSpawn() end
end
]]
local enter=assert(load((source:gsub('local opened = false','local opened = true',1))..'\n'..harness,'@client/main.lua'))()
local scene=assert(callbacks.characterScene)
function CreateThread(fn)fn()end
local function stage()
    local response
    scene({action='stage',ticket=17,destination='keys',preset=preset.id,wear=wear},function(r)response=r end)
    assert(response and response.ok,response and response.error or 'no reply')
    assert(placed>=2 and model==tonumber(preset.model) and writes==0)
end
model=tonumber(preset.model)
local rebuilds=0
SetGameMouseBlocked,GetPedBodyControls=noop,noop
function SetPlayerOutfit()rebuilds=rebuilds+1 return false end
BMConfig.fastLoad=true
local o=assert(BMOutfit.capture(42,preset.model))
local function fastStage(snapshot,choices,who)
    local response
    scene({action='stage',ticket=18,destination='keys',preset=preset.id,wear=choices,
        citizen_id=who,revision=1,outfit=snapshot},function(r)response=r end)
    assert(response and response.ok)
end
function SetPlayerOutfit(h,v)
    assert(#h==#rows and #h==#v and h[#h] and #h<=64)
    rebuilds=rebuilds+1
    return true
end
fastStage(o,wear,101)
assert(rebuilds==0 and writes==0,'matching preview needs no second write')
fastStage(nil,wear,101)
assert(BMOutfit.staged.outfit and BMOutfit.staged.ticket==18)
for i=5,#rows do rows[i]=nil end
local stock=assert(BMOutfit.capture(42,preset.model))
rows[1].hash=999
function SetPlayerOutfit(ids,vs)
    rebuilds=rebuilds+1
    for i,h in ipairs(ids) do rows[i].hash=h end
    return true
end
fastStage(stock,{},102)
assert(rebuilds==1)
rows[1].hash=999
function SetPlayerOutfit()rebuilds=rebuilds+1 return false end
fastStage(stock,{},102)
fastStage(stock,{},102)
assert(rebuilds==3,'skip failed revision')
fastStage(stock,{},103)
assert(rebuilds==5,'independent character')
print('Fast stage, ordinary wardrobe migration, legacy fallback and character isolation passed')

-- A positive return is a request, not proof. An unchanged live outfit fails
-- twice and must be skipped on the next visit, even across script reloads.
local marker={}
function SetResourceKvp(k,v)marker[k]=v end
function GetResourceKvpString(k)return marker[k] end
function SetPlayerOutfit()rebuilds=rebuilds+1 return true end
fastStage(o,{},104)
assert(rebuilds==7 and marker.bm3_skip_104)
dofile('client/outfit.lua')
fastStage(o,{},104)
assert(rebuilds==7)
fastStage({v=2,model=preset.model,items={{h='bad'}}},{},105)
assert(rebuilds==7 and not marker.bm3_skip_105)
-- Check capture on the real NUI save request, with no DB or network.
local sent
function TriggerServerEvent(name,id,data)sent=data end
function SetTimeout()end
rows[#rows+1]={hash=90001,variant=7,category=0x2B7F9BC8}
callbacks.characterRequest({action='saveOutfit',preset=preset.id,wear={},slot=1},function()error('unexpected refusal')end)
assert(sent and sent.outfit and #sent.outfit.items==5)
print('Readback mismatch, persistent skip, corrupt snapshot and autosave passed')

-- The asynchronous check must wait for arrival, fade and collision, and
-- abandon delayed work when a different session takes over.
local worker,checks,flying,fade,collision=nil,0,true,false,false
function CreateThread(fn) worker=coroutine.create(fn) end
function Wait(ms)assert(ms==250)coroutine.yield()end
function BMConfig.arrivalActive()return flying end
function GetIsLoadingScreenActive()return false end
function IsScreenFadedIn()return fade end
function HasCollisionLoadedAroundEntity()return collision end
function BMOutfit.checkSpawn(p,m,l,valid)
    assert(valid() and p==42 and m==preset and l.bm_ped==preset.id)
    checks=checks+1
    return true,'matched'
end
local function ticks(n)
    for _=1,n do local ok,err=coroutine.resume(worker) assert(ok,err) end
end
enter({bm_ped=preset.id},'one')
assert(worker and checks==0)
ticks(4)
flying=false
ticks(4)
fade=true
ticks(4)
collision=true
ticks(2)
assert(checks==0)
ticks(1)
assert(checks==1 and coroutine.status(worker)=='dead')
enter({bm_ped=preset.id},'two')
ticks(1)
enter(nil,nil)
ticks(1)
assert(checks==1 and coroutine.status(worker)=='dead')
print('Asynchronous arrival, fade, collision and logout cancellation passed')
