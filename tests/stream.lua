dofile('config.lua')
dofile('shared/wear_slots.lua')
dofile('shared/outfit.lua')
dofile('client/outfit.lua')
local A=BMOutfit
local now,due,partsDue=0,0,0
local rows,kv={},{}
local function initialize()
    rows={}
    for _,slot in ipairs({0x378AD10C,0xEA24B45E,0x3817131D,0x44925BFD,0x2B7F9BC8,0xB7174333}) do
        rows[#rows+1]={hash=slot,category=slot,variant=7}
    end
end
initialize()
function GetGameTimer() return now end
function Wait(t) now=now+t end
function PlayerPedId()return 8 end
function GetEntityModel()return 100 end
function GetPlayerModelChangeState()return 2 end
function GetPlayerOutfitNow()return rows end
local broken,omit,readyAt=false,false,nil
A.reader={live=function()
    if now<due then return nil,nil,'busy' end
    due=now+100
    if readyAt and now>=readyAt then initialize() readyAt=nil end
    local slots={}
    for _,x in ipairs(rows) do slots[x.category]=x end
    return rows,slots
end}
function GetPlayerOutfitComponents()
    if now<partsDue then return nil,'busy' end
    partsDue=now+100
    if broken then return {rows[2],rows[3]} end
    if omit then return {table.unpack(rows,1,5)} end
    return rows
end
function SetResourceKvp(k,v)kv[k]=v end
function GetResourceKvpString(k)return kv[k] end
local refs='v1:6af783d4:0000000000000064:010100000000803f'..string.rep('1',24)
function GetPlayerOutfitRefs()return refs end
local preset={model='0x0000000000000064'}
local base=assert(A.assemble(8,preset,{wear={}}))
assert(base.refs==refs and not A.validRefs(refs,'0x0000000000000065'))
A.hair,A.styles=function()end,function()end
A.begin(8,preset,{},base)
local saved=assert(A.forSave(8,'0x0000000000000064',{wear={}}))
for _,part in ipairs(saved.items) do assert(part.rendered==true) end
assert(saved.refs==refs)
A.clear()
local data={outfit=saved,wear={}}
local restored=0
function SetPlayerOutfitRefs(token)
    assert(token==refs)
    restored=restored+1
    return true
end
function GetPlayerOutfitRefsState()initialize() return 2 end
rows[1].hash=42
assert(A.replay(8,preset,data) and restored==1)
local builds=0
function RebuildPlayerOutfit()builds=builds+1 error('unexpected rebuild')end
function GetPlayerOutfitRefsState()initialize() broken=false omit=false return 2 end
broken=true
assert(A.replay(8,preset,data) and restored==2)
omit=true
assert(A.replay(8,preset,data) and restored==3)
broken=true
SetPlayerOutfitRefs=nil
assert(not A.replay(8,preset,data))
assert(not A.forSave(8,preset.model,{wear={}}))
broken=false
table.remove(rows,1)
function SetPlayerOutfitPiece(h) assert(h==0x378AD10C) readyAt=now+2350 return true end
assert(A.replay(8,preset,data) and not readyAt and builds==0)
print('Independent 100 ms reader limits, asset restore, missing face and clothes, refusal and delayed head passed')

local live=A.reader.live
A.reader.live=function()
    local items,slots,why=live()
    if slots then slots[0x378AD10C]=nil end
    return items,slots,why
end
local inferred=assert(A.forSave(8,'0x0000000000000064',{wear={}}))
assert(A.contains(inferred,saved))
print('Uncategorised head matched through components without losing its variant')

-- A fresh login can report the correct outfit and still omit a mesh.
A.reader.live=live
local missing
function GetPlayerOutfitComponents()
    local list={}
    for _,r in ipairs(rows) do if r.category~=missing then list[#list+1]=r end end
    return list
end
local repairs=0
function SetPlayerOutfitPiece(h,v,off)
    assert(h==missing and v==7 and not off)
    missing=nil
    repairs=repairs+1
    return true
end
function SetPlayerOutfit()error('unexpected bulk write')end
for slot in pairs(A.body) do
    missing=tonumber(slot,16)
    local ok,method=A.checkSpawn(8,preset,data)
    assert(ok and method=='pieces' and not missing)
end
assert(repairs==4)
print('All four hidden anatomical components restored individually on spawn')
local replaced=0
function SetPlayerOutfitPiece(h,v)
    assert(h==0xB7174333 and v==7)
    replaced=replaced+1
    rows[6].variant=v
    return true
end
rows[6].variant=3
assert(A.replay(8,preset,data))
assert(replaced==1 and rows[6].variant==7)
print('Piece write selected for a single variation change')
