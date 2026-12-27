-- Bledar regression using synthetic rows or a local capture supplied by the test runner.
dofile('config.lua')
dofile('shared/wear_slots.lua')
dofile('shared/outfit.lua')
dofile('client/outfit.lua')
local A=BMOutfit
local m='0x40BE76D2B3922BDB'
local preset={id='npc-40be76d2b3922bdb',model=m,group='Men'}
local token='v1:6af783d4:40be76d2b3922bdb:010100000000803f'..string.rep('1',24)
local clock,rows,slots,jobs,writes=0,{},{},{},{}
local function add(h,v,c)
    slots[h]=c
    rows[c]={hash=h,variant=v,category=c}
end
if fixture then
    for _,r in ipairs(fixture) do add(table.unpack(r)) end
else
    for c in pairs(A.body) do add(tonumber(c,16),0,tonumber(c,16)) end
    add(0xAB93890A,0,0x2B7F9BC8)
    for _,c in ipairs({0xB7174333,0x1D4C528A,0xB82D0DBA,0x777EC6EF}) do add(c,0,c) end
end
local torso=rows[0x3817131D].hash
local original={}
for c,r in pairs(rows) do original[c]=r end
function PlayerPedId() return 1 end
function GetEntityModel() return tonumber(m) end
function GetGameTimer() return clock end
function Wait(t) clock=clock+t end
function CreateThread(fn) jobs[#jobs+1]=fn end
function GetPlayerModelChangeState() return 2 end
function GetPlayerOutfitRefs() return token end
local restored=0
function SetPlayerOutfitRefs(t)
    assert(t==token)
    restored=restored+1
    rows={}
    for c,r in pairs(original) do rows[c]=r end
    return true
end
function GetPlayerOutfitRefsState() return 2 end
function GetPlayerOutfitNow()
    local out={}
    for _,r in pairs(rows) do out[#out+1]=r end
    return out
end
GetPlayerOutfitComponents=GetPlayerOutfitNow
function SetPlayerOutfitPiece(h,v,off)
    local c=assert(slots[h])
    writes[#writes+1]=h
    if off then rows[c]=nil else add(h,v,c) end
    return true
end
A.reader={live=function()return GetPlayerOutfitNow(),rows end}
A.catalogue,A.layers,A.index={},{},slots
A.slot=function(h)return slots[h]end
A.styles,A.hair=function()end,function()end
for _,t in ipairs({{0xF767B83D,0x1B3E549C,'Shirts','Base'},{0x0691474E,0x917311A8,'Shorts','Bottoms'},{0x376B69E8,0xD7C6BADD,'Shoes','Footwear'}}) do
    slots[t[1]]=t[2]
    A.catalogue[t[1]]={slot=t[3],group=t[3],layer=t[4]}
    A.layers[t[2]]=t[4]
end
A.layers[0xB7174333]='Base'
A.layers[0x1D4C528A]='Bottoms'
A.layers[0x777EC6EF]='Footwear'
local o=assert(A.replay(1,preset,{wear={}}))
assert(o.refs==token)
A.begin(1,preset,{},o)
local d={wear={Shirts='F767B83D',Shorts='0691474E',Shoes='376B69E8',['off:B82D0DBA']='off'},styles={}}
for _,v in ipairs({'D0E9DCBF','F656C40F','44E21C90'}) do
    d.styles.s1B3E549CF767B83D=v
    local n=#writes
    assert(A.edit(1,preset,d))
    jobs[#jobs]()
    assert(rows[0x1B3E549C].variant==tonumber(v,16))
    assert(rows[0x3817131D].hash==torso and not rows[0xB82D0DBA] and not rows[0xB7174333])
    if v=='44E21C90' then assert(#writes==n+2 and writes[#writes]==torso) end
    if fixture then assert(#GetPlayerOutfitNow()==57) end
end
local final=assert(A.forSave(1,m,d))
assert(A.save(d,final,preset) and d.outfit.refs==token)
local loaded=assert(A.load(d,preset,d))
assert(not A.validRefs(token..'ff',m))
A.clear()
rows[0x378AD10C]=nil
assert(A.replay(1,preset,{wear=d.wear,outfit=loaded,styles=d.styles}))
assert(restored==1 and rows[0x378AD10C] and rows[0x3817131D].hash==torso)
print('PASS Bledar, shirt 3/3 states, shorts, shoes, no jacket, Finish and replay',#GetPlayerOutfitNow())
