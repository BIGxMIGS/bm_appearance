dofile('config.lua')
dofile('shared/wear_slots.lua')
dofile('shared/outfit.lua')
dofile('client/outfit.lua')
dofile('client/inventory.lua')
local methods,result,clock={},nil,0
local shirt=0xB7174333
local rows={}
for _,id in ipairs({0x378AD10C,0xEA24B45E,0x3817131D,0x44925BFD,0x2B7F9BC8,shirt}) do
    table.insert(rows,{category=id,hash=id,variant=2})
end
function GetPlayerOutfitNow()return rows end
function GetGameTimer()return clock end
function PlayerPedId()return 1 end
function GetEntityModel()return 99 end
function IsEntityDead()return false end
function Wait(n)clock=clock+n end
function SetPlayerOutfitPiece(h,v,remove)
    assert(not remove)
    rows[6].hash,rows[6].variant=h,v
    return true
end
function exports(name,fn)methods[name]=fn end
function CreateThread(fn)fn()end
function TriggerEvent(name,request,id,ok,why,count)
    result={ok=ok,id=id,reason=why,completed=count}
end
local function read()
    local state={}
    for _,r in ipairs(rows) do state[r.category]=r end
    return state
end
BMOutfit.reader={live=function()return rows,read()end}
local function same(a,b)return a and b and a.hash==b.hash and a.variant==b.variant end
BMConfig.installInventory({session=function()return 100,9,0,1 end,read=read,anatomy={},catalogue={},
    matches=same,slot=function()return shirt end})
local x={slot='B7174333',hash='00000007',variant='00000003'}
assert(not methods.ApplyEquippedPiece(100,x,'id'))
BMConfig.clothingAfterEntry='inventory'
assert(not methods.ApplyEquippedPiece(101,x,'id'))
assert(not methods.ApplyEquippedSet(100,{x,x},'id'))
assert(methods.ApplyEquippedPiece(100,x,'id'))
assert(result.ok and result.completed==1 and result.id==100)
local worn=methods.GetEquippedSet()
assert(worn.ok and worn.pieces[1].hash==x.hash and worn.pieces[1].variant==x.variant)
x.hash='00000004'
x.remove=true
assert(methods.ApplyEquippedPiece(100,x,'id2'))
assert(not result.ok and result.reason=='stale_piece' and rows[6].hash==7)
print('Equipment ownership mode, citizen isolation, duplicate rejection and stale removal passed')
