-- Standalone Lua 5.4, synthetic game state and clock.
BMConfig={fastLoad=true,clothingAfterEntry='creator'}
function RegisterCommand() end
dofile('shared/wear_slots.lua')
dofile('shared/outfit.lua')
dofile('client/outfit.lua')
local F=BMOutfit
local preset={model='0xFEDCBA9876543210',group='Men'}
local rows,clock,calls,whole={},0,0,0
local slot={[1]=0x378AD10C,[2]=0xEA24B45E,[3]=0x3817131D,[4]=0x44925BFD,
    [5]=0xB7174333,[6]=0xB7174333,[7]=0x1D4C528A,[8]=0x917311A8,[9]=0x1B3E549C}
local function add(h,v) rows[#rows+1]={hash=h,variant=v or 0,category=slot[h]} end
for i=1,5 do add(i) end
function PlayerPedId()return 42 end
function GetEntityModel()return tonumber(preset.model) end
function GetGameTimer()return clock end
function Wait(ms)clock=clock+ms end
function GetPlayerOutfit()error('stale read')end
function GetPlayerOutfitNow()return rows end
local reject=false
function SetPlayerOutfit(ids,vs)
    assert(#ids==#vs and #ids<=64)
    whole=whole+1
    if reject then return false end
    rows={}
    for i,id in ipairs(ids) do add(id,vs[i]) end
    return true
end
function SetPlayerOutfitPiece(h,v,remove)
    calls=calls+1
    if reject then return false end
    for i,p in ipairs(rows) do if p.category==slot[h] then table.remove(rows,i) break end end
    if not remove then add(h,v) end
    return true
end
F.slots=function(list)
    local map={}
    for _,p in ipairs(list) do map[p.category]=p end
    return map
end
F.reader={live=function()local r=GetPlayerOutfitNow() return r,F.slots(r)end,equal=function(a,b)
    if not a then return false end
    for k,p in pairs(a) do if not b[k] or p.hash~=b[k].hash then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end}
F.catalogue,F.index,F.pairs={},{},{}
for h=5,9 do F.catalogue[h]={sex=1,slot=({[7]='bottom',[8]='Shorts'})[h] or 'top'} end
F.layers={[slot[7]]='Bottoms',[slot[8]]='Bottoms'}
F.slot=function(h)return F.index[h] or (h==6 and 0 or slot[h]) end
F.hair,F.styles=function()end,function()end
local o=assert(F.capture(42,preset.model))
assert(o.items[1].h=='00000005' and #o.items==5)
local profile={wear={top='00000005'}}
F.store(profile,o,preset)
assert(F.load(profile,preset,profile))
profile.wear={}
assert(not F.load(profile,preset,profile),'bag invalidation')
assert(not F.validate(o,'0x1'))
local item=o.items[1]
item.extra=true
assert(not F.validate(o,preset.model))
item.extra=nil
item.v='ABC'
assert(not F.validate(o,preset.model))
item.v='00000000'
o.items[65]=item
assert(not F.validate(o,preset.model))
o.items[65]=nil
local last=table.remove(o.items)
assert(not F.validate(o,preset.model))
table.insert(o.items,last)
assert(not F.validate(o,preset.model,{['off:B7174333']='off'}))
local migrated={wear={top='00000005'}}
F.store(migrated,o,preset)
BMConfig.fastLoad=false
assert(not F.load(migrated,preset,migrated))
BMConfig.fastLoad='capture'
assert(F.load(migrated,preset,migrated))
BMConfig.fastLoad=true
F.begin(42,preset,{},o)
local function change(wear)
    return F.edit(42,preset,{wear=wear})
end
do
    local single,n=SetPlayerOutfitPiece,whole
    SetPlayerOutfitPiece=function()return false,'unknown item' end
    local ok,why=change({top='00000006'})
    assert(ok==false and why:find('unknown item') and not F.index[6] and whole==n)
    local tries=0
    SetPlayerOutfitPiece=function(...)
        tries=tries+1
        if tries<4 then return false,'busy' end
        return single(...)
    end
    assert(change({top='00000006'}) and tries==4 and whole==n)
    local start=clock
    SetPlayerOutfitPiece=function()return false,'busy' end
    ok,why=change({top='00000005'})
    assert(ok==false and why:find('busy') and clock-start==1200 and whole==n and F.slots(rows)[slot[6]].hash==6)
    SetPlayerOutfitPiece=single
end
assert(change({top='00000006'}) and F.index[6]==slot[6] and calls==1)
assert(change({top='00000006',bottom='00000007'}))
assert(change({top='00000006',Shorts='00000008'}))
assert(not F.slots(rows)[slot[7]] and F.slots(rows)[slot[8]])
assert(F.edit(42,preset,{reset=true,wear={}}))
assert(F.slots(rows)[slot[5]].hash==5 and not F.slots(rows)[slot[8]])
assert(change({top='DEADBEEF'})==false)
F.catalogue[6].sex=2
assert(change({top='00000006'})==false)
F.catalogue[6].sex=1
reject=true
assert(change({top='00000006'})==false)
reject=false
F.begin(42,preset,{},o)
assert(change({top='00000006'}))
F.clear()
assert(change({top='00000006'})==nil)
print('Snapshot validation, discovery, swaps, reset, retry and isolation passed')

-- Migration from saved styles with unreported ink, empty regular shoes and boots.
slot[10],slot[11]=0x777EC6EF,0xD7C6BADD
F.layers[slot[10]],F.layers[slot[11]]='Footwear','Footwear'
F.catalogue[10],F.catalogue[11]={slot='Shoes',sex=1},{slot='Shoes',sex=1}
F.catalogue[12]={group='Tattoos',sex=1}
BMConfig.clothing={['0000000C']=true}
local legacy={styles={},wear={Shoes='0000000A',['off:D7C6BADD']='off',['ink:0000000C']='0000000C'}}
for _,h in ipairs({1,2,3,4,10}) do legacy.styles[('s%08X%08X'):format(slot[h],h)]='00000000' end
local planned=assert(F.fromStyles(preset,legacy))
local n=whole
assert(F.replay(42,preset,legacy))
assert(whole==n and F.replay(42,preset,legacy) and whole==n,'small wardrobe delta must preserve model')
F.store(legacy,planned,preset)
assert(F.load(legacy,preset,legacy))
F.begin(42,preset,legacy,planned)
local shoes={Shoes='0000000B',['off:D7C6BADD']='off',['ink:0000000C']='0000000C'}
assert(change(shoes))
assert(not shoes['off:D7C6BADD'] and F.slots(rows)[slot[11]] and not F.slots(rows)[slot[10]])
assert(change(legacy.wear))
assert(F.slots(rows)[slot[10]] and not F.slots(rows)[slot[11]])
print('Legacy migration, unreported tattoo and shoe/boot swaps passed')

slot[90001]=0x2B7F9BC8
add(90001,7)
F.begin(42,preset,legacy,assert(F.capture(42,preset.model)))
-- Two separate menu entries can resolve to one native slot. Test both
-- click orders, preserving a third layer through the save/reload boundary.
slot[13],slot[14],slot[15]=0x917311A8,0x917311A8,0x4E347DC1
F.catalogue[13]={slot='Shorts',sex=1}
F.catalogue[14]={slot='Skirts',sex=1}
F.catalogue[15]={slot='Leggings',sex=1,layer='Leggings'}
for _,reverse in ipairs({false,true}) do
    local a,b='0000000D','0000000E'
    local data={wear={Shorts=a,Skirts=b,Leggings='0000000F',['off:917311A8']='off'},
        selectionOrder=reverse and {b,a} or {a,b}}
    assert(F.edit(42,preset,data))
    local winner=reverse and 'Shorts' or 'Skirts'
    local loser=reverse and 'Skirts' or 'Shorts'
    assert(data.wear[winner] and not data.wear[loser] and not data.wear['off:917311A8'])
    assert(data.wear.Leggings and F.slots(rows)[slot[13]].hash==(reverse and 13 or 14))
    local live=assert(F.forSave(42,preset.model,data))
    F.store(data,live,preset)
    assert(F.load(data,preset,data) and F.replay(42,preset,data))
end
-- Without an explicit click list, the newly added piece wins over existing wear.
local swap={Shorts='0000000D',Skirts='0000000E',Leggings='0000000F'}
assert(change(swap) and not swap.Shorts and swap.Skirts and swap.Leggings)
-- Different native categories sharing a layer have the same precedence.
local layered={Skirts='0000000E',bottom='00000007',Leggings='0000000F'}
assert(change(layered) and layered.bottom and not layered.Skirts and layered.Leggings)
print('Newest selection wins across shared slots and layers, saved and replayed')

-- The costume can be either a saved selection or a default model component.
do
    local suit=0xAD37E894
    slot[suit]=0x596DBAB8
    F.catalogue[suit]={group='One-pieces',slot='Dresses',layer='Dress',sex=2}
    preset.group='Women'
    slot[16]=0xD7C6BADD
    F.catalogue[16]={slot='Shoes',sex=2}
    local function reset()
        rows={}
        for i=1,4 do add(i) end
        add(90001,7)
        add(16)
        add(suit)
        F.begin(42,preset,{wear={Dresses='AD37E894',Shoes='00000010'}},assert(F.capture(42,preset.model)))
    end
    reset()
    local bulk=SetPlayerOutfit
    local sticky=true
    function SetPlayerOutfit(ids,vs)
        if sticky then sticky=false return true end
        return bulk(ids,vs)
    end
    local removed={Shoes='00000010',['off:596DBAB8']='off'}
    assert(change(removed))
    assert(not F.slots(rows)[slot[suit]] and F.slots(rows)[slot[16]])
    SetPlayerOutfit=bulk
    local layers={top=0xB7174333,Shirts=0x1B3E549C,Shorts=0x917311A8,Skirts=0xA0E3AB7F,
        Vests=0x485EE834,Hoodies=0x70D4BE6A,bottom=0x1D4C528A,Tank=0x3F50F104}
    for k,c in pairs(layers) do
        reset()
        local key=k
        slot[17]=c
        F.catalogue[17]={slot=key,sex=2}
        F.layers[c]=({top='Base',Tank='Tank',Shirts='Base',Hoodies='Mid',Vests='Outer'})[k] or 'Bottoms'
        local nextWear={[key]='00000011',Shoes='00000010'}
        assert(change(nextWear),k)
        assert(nextWear['off:596DBAB8']=='off' and not F.slots(rows)[slot[suit]] and F.slots(rows)[c])
        local data={wear=nextWear}
        F.store(data,F.forSave(42,preset.model,data),preset)
        assert(F.load(data,preset,data) and F.replay(42,preset,data))
        assert(change({Dresses='AD37E894',Shoes='00000010'}))
        assert(not F.slots(rows)[c] and F.slots(rows)[slot[suit]] and F.slots(rows)[slot[16]])
    end
    slot[17]=0x1B3E549C
    F.catalogue[17]={slot='Shirts',layer='Base',sex=2}
    reset()
    F.catalogue[suit]=nil
    local result=assert(F.plan(F.capture(42,preset.model),{{h='00000011',c=('%08X'):format(slot[17]),v='00000000'}}))
    for _,p in ipairs(result.items) do assert(p.h~='AD37E894') end
    print('Costume removal, retained costume retry, separates, footwear and reconnect passed')
end

-- Every category gets the same verified fast-save path. The catalogue test
-- supplies real wardrobe IDs and synthetic categories, never used in game.
if testWardrobe then
    local count,groups,hair,colours=0,{},0,0
    local native={Hair=0x864B03AE,['Hair colour']=0x83BC550A}
    local bulk,now=SetPlayerOutfit,GetPlayerOutfitNow
    local base={v=2,model=preset.model,items={}}
    base.items[5]={h='00015F91',c='2B7F9BC8',v='00000007'}
    for i=1,4 do base.items[i]={h=('%08X'):format(i),c=('%08X'):format(slot[i]),v='00000000'} end
    for _,item in ipairs(testWardrobe) do
        local h=tonumber(item.id,16)
        F.catalogue[h]=item
        preset.group=item.sex==2 and 'Women' or 'Men'
        local k=item.group=='Tattoos' and 'ink:'..item.id or item.slot
        item.slot=k
        slot[h]=native[item.slot] or item.nativeSlot and tonumber(item.nativeSlot,16) or 0x60000000+count
        rows={}
        for i=1,4 do add(i) end
        add(90001,7)
        F.begin(42,preset,{},base)
        local data={wear={[k]=item.id}}
        local assembled=assert(F.assemble(42,preset,data),item.id)
        assert(#assembled.items==6 and assembled.items[1].h==item.id)
        -- Simulate a cold stream that reports the previous look for 840 ms.
        local old,started={table.unpack(rows)},clock
        GetPlayerOutfitNow=function()return clock-started<=840 and old or rows end
        local writes=whole+calls
        assert(F.edit(42,preset,data),item.id)
        assert(whole+calls==writes+1 and clock-started==1080,item.id)
        GetPlayerOutfitNow=now
        local before=clock
        local result=assert(F.forSave(42,preset.model,data),item.id)
        assert(clock-before==120 and #result.items==6 and result.items[1].h==item.id,item.id)
        F.store(data,result,preset)
        assert(F.load(data,preset,data),item.id)
        -- On an ignored snapshot the direct fallback must prove the same ID.
        rows={}
        for i=1,4 do add(i) end
        add(90001,7)
        F.begin(42,preset,{},base)
        SetPlayerOutfit=function()return true end
        assert(F.edit(42,preset,data) and F.slots(rows)[slot[h]].hash==h,item.id)
        SetPlayerOutfit=bulk
        if item.slot=='Hair' then hair=hair+1 end
        if item.slot=='Hair colour' then colours=colours+1 end
        groups[item.group]=true
        count=count+1
    end
    print(('Delayed stream and ignored snapshot tested including %d hairstyles and %d dyes'):format(hair,colours))
    local n=0
    for _ in pairs(groups) do n=n+1 end
    print(('Fast preview, save and reload passed for %d items across %d groups'):format(count,n))
end

-- A successful write can silently drop the inherited colour.
do
    preset.group='Women'
    slot[61],slot[62],slot[63]=0x864B03AE,0x864B03AE,0x83BC550A
    F.catalogue[61],F.catalogue[62]={slot='Hair'},{slot='Hair'}
    F.catalogue[63]={slot='Hair colour'}
    rows={}
    for i=1,4 do add(i) end
    add(63,17)
    add(61)
    F.begin(42,preset,{},assert(F.capture(42,preset.model)))
    local bulk=SetPlayerOutfit
    SetPlayerOutfit=function(ids,vs)
        assert(ids[1]==62 and ids[2]==63 and vs[2]==17)
        rows={}
        for i=1,4 do add(i) end
        add(62)
        return true
    end
    assert(change({Hair='0000003E'}))
    SetPlayerOutfit=bulk
    assert(F.slots(rows)[slot[62]].hash==62 and F.slots(rows)[slot[63]].variant==17)
    print('Dropped hair colour recovered with exact dye variant')
end

-- The right shirt alone is insufficient. Simulate both an absent torso
-- in the outfit and a hidden component despite an intact outfit read.
do
    local bulk=SetPlayerOutfit
    preset.group='Women'
    slot[70],slot[71]=0x1B3E549C,0x1B3E549C
    F.catalogue[70],F.catalogue[71]={slot='Shirts'},{slot='Shirts'}
    for _,mode in ipairs({'transient','missing','component','replacement'}) do
        rows={}
        for i=1,4 do add(i) end
        add(70)
        local attempts=0
        local single=SetPlayerOutfitPiece
        SetPlayerOutfitPiece=nil
        F.begin(42,preset,{wear={Shirts='00000046'}},assert(F.capture(42,preset.model)))
        GetPlayerOutfitComponents=function()
            local seen={{category=slot[1],hash=1},F.slots(rows)[slot[71]]}
            if mode~='component' or F.slots(rows)[slot[71]].hash~=71 then
                seen[3]={category=slot[3],hash=3}
            end
            return seen
        end
        SetPlayerOutfit=function(ids,vs)
            assert(bulk(ids,vs))
            if F.slots(rows)[slot[71]].hash==71 then
                attempts=attempts+1
                for i,p in ipairs(rows) do
                    if p.hash==3 then
                        if mode=='replacement' then p.hash=1001
                        elseif mode=='missing' or (mode=='transient' and attempts==1) then table.remove(rows,i) end
                        break
                    end
                end
            end
            return true
        end
        local ok=change({Shirts='00000047'})
        assert(ok==(mode=='transient') and attempts==2,mode)
        assert(F.slots(rows)[slot[3]].hash==3)
        assert(F.slots(rows)[slot[71]].hash==(ok and 71 or 70))
        GetPlayerOutfitComponents=nil
        SetPlayerOutfit=bulk
        SetPlayerOutfitPiece=single
    end
    print('Missing, changed and component-only torso loss retried or rolled back')
end

do
    local base={model=preset.model,v=2,items={}}
    for i=1,4 do base.items[i]={c=('%08X'):format(slot[i]),h=('%08X'):format(i),v='00000000'} end
    local function part(c,k,l,g)
        local id=tonumber(c,16)
        F.catalogue[id]={slot=k,layer=l,group=g}
        return {c=c,h=c,v='00000000'}
    end
    local tank=part('3F50F104','Tank','Tank')
    local tee=part('B7174333','top','Base')
    local shirt=part('1B3E549C','Shirts','Base')
    local leggings=part('4E347DC1','Leggings','Leggings')
    local vest=part('485EE834','Vests','Outer')
    local jacket=part('B82D0DBA','outer','Outer')
    local dress=part('E067789F','Dresses','Dress','Dresses')
    local suit=part('596DBAB8','Dresses','Dress','One-pieces')
    local function check(order,expected)
        local result=assert(F.plan(base,order))
        assert(#result.items==#expected+4)
        for i,p in ipairs(expected) do assert(result.items[i].h==p.h) end
    end
    check({tank,tee,shirt},{tank,shirt})
    check({tee,tank},{tee,tank})
    check({leggings,vest,dress},{leggings,vest,dress})
    check({dress,vest},{dress,vest})
    check({leggings,vest,suit},{leggings,suit})
    check({suit,vest},{vest})
    check({jacket,leggings,suit},{jacket,leggings,suit})
    check({suit,jacket,leggings},{suit,jacket,leggings})
    check({tank,tee,dress},{dress})
    check({dress,tank,tee},{tank,tee})
    print('Native planner multi-layer exclusivity and independent garments passed')
end

do
    slot[80],slot[81]=0x864B03AE,0x3F50F104
    F.catalogue[80]={slot='Hair',group='Hair'}
    F.catalogue[81]={slot='Tank',layer='Tank',group='Tops'}
    local single=SetPlayerOutfitPiece
    for _,lose in ipairs({'none','hair','head'}) do
        rows={}
        for i=1,4 do add(i) end
        add(80)
        F.begin(42,preset,{},assert(F.capture(42,preset.model)))
        local n=whole
        SetPlayerOutfitPiece=function(...)
            local accepted=single(...)
            if lose=='hair' then table.remove(rows,5) elseif lose=='head' then table.remove(rows,1) end
            return accepted
        end
        assert(change({Tank='00000051'}))
        assert(whole==n+(lose=='none' and 0 or 1))
        local live=F.slots(rows)
        assert(live[slot[1]].hash==1 and live[slot[80]].hash==80 and live[slot[81]].hash==81)
    end
    SetPlayerOutfitPiece=single
    print('Single garment preserved head and hair, recovered missing head or hair')
end

do
    slot[82],slot[83]=0x596DBAB8,0x1B3E549C
    F.catalogue[82]={slot='Dresses',layer='Dress',group='One-pieces'}
    F.catalogue[83]={slot='Shirts',layer='Base',group='Shirts'}
    rows={}
    for i=1,4 do add(i) end
    add(80) add(82)
    F.begin(42,preset,{wear={Dresses='00000052'}},assert(F.capture(42,preset.model)))
    local n=whole
    local single=SetPlayerOutfitPiece
    SetPlayerOutfitPiece=function(h,...)
        if h==83 then return false,'invalid piece' end
        return single(h,...)
    end
    local ok,why=change({Shirts='00000053'})
    assert(ok==false and why:find('invalid piece') and whole==n and F.slots(rows)[slot[82]])
    SetPlayerOutfitPiece=single
    n=whole
    assert(change({Shirts='00000053'}))
    local live=F.slots(rows)
    assert(n==whole and live[slot[83]] and not live[slot[82]] and live[slot[80]] and live[slot[1]])
    print('One-piece to shirt preserved the head and hair without rebuilding')
end

-- Model recovery must take the fresh model's head, even if the previous
-- style map still contains the same hash with a different variant.
do
    rows={}
    for i=1,4 do add(i) end
    add(80)
    F.begin(42,preset,{wear={}},assert(F.capture(42,preset.model)))
    local data={wear={Tank='00000051'},styles={s378AD10C00000001='DEADBEEF'}}
    assert(F.edit(42,preset,data))
    local live=F.slots(rows)
    assert(live[0x378AD10C].hash==1 and live[0x378AD10C].variant==0)
    print('Fresh model head ID and variant survive stale style data')
end

-- A shirt swap must not redefine the character, even after cache loss.
do
    local model={model=preset.model,id='original'}
    local saved={bm_ped=model.id,wear={},styles={}}
    local snap={v=2,model=model.model,items={}}
    local i=0
    for c in pairs(F.identitySlots) do
        i=i+1
        local h=('%08X'):format(10000+i)
        saved.styles['s'..c..h]='44E21C90'
        snap.items[i]={c=c,h=h,v='44E21C90'}
    end
    local prior=assert(F.identity(saved,model,true))
    local profile={wear={},styles={}}
    local first=snap.items[1]
    local original=first.h
    first.h='DEADBEEF'
    assert(not F.store(profile,snap,model,saved),'legacy identity must survive first save')
    first.h=original
    assert(F.store(profile,snap,model,saved))
    assert(F.load(profile,model,profile))
    for _,p in ipairs(snap.items) do
        local h=p.h
        p.h='FEEDABCD'
        assert(not F.store({wear={}},snap,model,profile),p.c)
        assert(profile.identity.parts[p.c]==h..p.v)
        p.h=h
    end
    local shirt={wear={},styles={s378AD10CDEADBEEF='00000000',s864B03AE12345678='00000000'}}
    assert(F.store(shirt,nil,model,profile))
    assert(shirt.identity.parts['378AD10C']==prior.parts['378AD10C'])
    assert(not shirt.styles.s378AD10CDEADBEEF and shirt.styles.s864B03AE12345678)
    local row={wear={},styles={}}
    assert(not F.load(shirt,model,row))
    for c,value in pairs(prior.parts) do assert(row.styles['s'..c..value:sub(1,8)]==value:sub(9)) end
    assert(not F.identity(profile,{model='0x1111',id='other'},true))
    saved.styles.s378AD10CDEADBEEF='00000000'
    assert(not F.identity(saved,model,true))
    assert(not F.plan(snap,{{c='96EDAE5C',h='12345678',v='00000000'}}))
    print('Nine identity slots locked, legacy migration, cache invalidation and model isolation passed')
end

-- A tee displaces the face and changes an unrelated variant. Neither should
-- require a whole-outfit write, even with an incomplete first native read.
do
    rows={}
    for i=1,5 do add(i,100+i) end
    slot[91],slot[92]=0x2B7F9BC8,0x7FE84E9E
    add(91,200)
    add(92,201)
    F.catalogue[6]={slot='top',group='Tops'}
    F.index[6]=slot[6]
    F.slot=function(h)return slot[h] end
    local single,bulk=SetPlayerOutfitPiece,whole
    local writes={}
    SetPlayerOutfitPiece=function(h,v,off)
        writes[h]=(writes[h] or 0)+1
        assert(single(h,v,off))
        if h==6 then
            table.remove(rows,1)
            F.slots(rows)[slot[92]].variant=0
        end
        return true
    end
    F.begin(42,preset,{},assert(F.capture(42,preset.model)))
    local draft={wear={top='00000006'}}
    assert(F.edit(42,preset,draft))
    assert(writes[6]==1 and writes[1]==1 and writes[92]==1 and not writes[91] and whole==bulk)
    local final=assert(F.forSave(42,preset.model,draft))
    assert(F.save(draft,final,preset))
    assert(F.contains(F.load(draft,preset,draft),final))
    local live=F.slots(rows)
    assert(live[slot[92]].variant==201 and live[slot[1]].variant==101 and live[slot[91]].variant==200)
    print('Tee change restored only displaced face and watch variant, then round-tripped Finish')
end
