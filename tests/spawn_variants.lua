-- Real shared validation and client reconciliation, simulated VI:MP natives.
dofile('config.lua')
assert(BMConfig.allowReEdit==true)
dofile('shared/wear_slots.lua')
dofile('shared/outfit.lua')
function RegisterCommand() end
dofile('client/outfit.lua')
assert(loadfile('server/main.lua'))
local F=BMOutfit
local preset={model='123',id='test'}
local skin,shirt=0x2B7F9BC8,0xB7174333
local t,bulk,piece,rows,slots=0,0,0,{},{}
local function add(h,c,v)
    rows[#rows+1]={hash=h,category=c,variant=v}
    slots[h]=c
end
for c in pairs(F.body) do add(100+#rows,tonumber(c,16),12) end
add(105,shirt,8)
function PlayerPedId()return 42 end
function GetEntityModel()return 123 end
function GetGameTimer()return t end
function Wait(ms)t=t+ms end
function GetPlayerOutfitNow()return rows end
function SetPlayerOutfit(h,v)
    bulk=bulk+1
    rows={}
    for i,id in ipairs(h) do add(id,assert(slots[id]),v[i]) end
    return true
end
function SetPlayerOutfitPiece(h,v,remove)
    piece=piece+1
    assert(not remove)
    if onWrite then onWrite(h) end
    for _,r in ipairs(rows) do if r.hash==h then r.variant=v return true end end
    add(h,shirt,v)
    return true
end
F.reader={
    live=function()
        local m={}
        for _,p in ipairs(rows) do m[p.category]={hash=p.hash,variant=p.variant} end
        return rows,m
    end,
    equal=function(a,b)
        for k,p in pairs(a) do
            if not b[k] or p.hash~=b[k].hash or p.variant~=b[k].variant then return false end
        end
        for k in pairs(b) do if not a[k] then return false end end
        return true
    end
}
local old=assert(F.capture(42,'123'))
assert(not F.forSave(42,'123',{wear={}}))
assert(not F.save({wear={}},old,preset))
add(106,skin,77)
local o=assert(F.forSave(42,'123',{wear={}}))
local profile={wear={},bm_ped=preset.id}
assert(F.save(profile,o,preset))
assert(profile.identity.parts['2B7F9BC8']=='0000006A0000004D')
local look={wear={}}
look.outfit=assert(F.load(profile,preset,look))
local function check(valid)return F.checkSpawn(42,preset,look,valid)end
local before=t
assert(check() and t==before and bulk==0 and piece==0)
local function change(c,v)
    for _,r in ipairs(rows)do if r.category==c then r.variant=v return end end
    error('missing category')
end
change(shirt,99)
assert(check() and piece==1 and bulk==0)
change(skin,55)
assert(check() and bulk==0 and piece==2)
assert(check() and bulk==0)
change(skin,1)
before=t
assert(not check(function()return t==before end) and bulk==0)
assert(not F.save({wear={}},F.capture(42,'123'),preset,profile))
assert(check() and bulk==0)
local legacy={bm_ped='test',styles={},wear={}}
for _,p in ipairs(o.items) do legacy.styles['s'..p.c..p.h]=p.v end
legacy.outfit=old
legacy.outfitIntent=F.intent(legacy)
local row={styles=legacy.styles,wear={}}
local upgraded=assert(F.load(legacy,preset,row))
assert(F.hasSkin(upgraded) and not F.hasSkin(old))
legacy.outfit=nil
change(skin,12)
assert(F.checkSpawn(42,preset,legacy) and bulk==0)
assert(F.save(legacy,o,preset,legacy) and legacy.identity.parts['2B7F9BC8'])
assert(not F.checkSpawn(42,preset,{wear={}}) and bulk==0)
local mesh,rebuilds=true,0
local _,map=F.reader.live()
local head=map[0x378AD10C].hash
function GetPlayerOutfitComponents()return mesh and {{category=0x378AD10C,hash=head},{category=shirt,hash=105}} or {{category=shirt,hash=105}} end
function RebuildPlayerOutfit() rebuilds=rebuilds+1 error("bulk write") end
function onWrite(h) assert(h==head) mesh=true end
local seen=assert(F.stageComponents(o))
mesh=false
assert(F.checkSpawn(42,preset,look,nil,seen) and rebuilds==0 and bulk==0)
assert(F.checkSpawn(42,preset,look,nil,seen) and rebuilds==0)
print('Component-only loss recovered once without replacing outfit')
print('Mandatory skin, matching fast path, clothing delta, skin repair, cancellation and legacy styles passed')
