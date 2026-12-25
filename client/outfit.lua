-- All game reads here bypass the one-second outfit cache.
local F=BMOutfit
local function trace(...) if BMConfig.debug then print(...) end end
local state
local function code(n)return ('%08X'):format(n & 0xffffffff) end
local function current(ped,model,valid)
    return PlayerPedId()==ped and GetEntityModel(ped)==tonumber(model) and (not valid or valid())
end
-- A true result queues a job. Only a live read can confirm it finished.
local function requestPiece(ped,model,valid,h,v,remove)
    local deadline=GetGameTimer()+1200
    repeat
        if not current(ped,model,valid) then return false,'Character changed.' end
        local ran,accepted,why=pcall(SetPlayerOutfitPiece,h,v,remove)
        if ran and accepted then return true end
        if not ran or why~='busy' or GetGameTimer()>=deadline then
            local reason=ran and (why or 'request refused') or 'native call failed'
            trace(('[BM3] piece=%s variant=%s remove=%s reason=%s'):format(code(h),code(v or 0),tostring(remove),tostring(ran and reason or accepted)))
            return false,'VI:MP clothing request failed ('..tostring(reason)..').'
        end
        Wait(60)
    until false
end
local function parts(o)
    local t={}
    for _,p in ipairs(o.items) do t[tonumber(p.c,16)]={hash=tonumber(p.h,16),variant=tonumber(p.v,16)} end
    return t
end
local function snapshot(model,rows,map)
    if not rows then return end
    local normal,body={},{}
    local cats={}
    for c,p in pairs(map) do
        if not p then return end
        cats[p.hash]=c
    end
    for _,p in ipairs(rows) do
        local c=cats[p.hash]
        if not c then return end
        local key=code(c)
        local list=F.identitySlots[key] and body or normal
        list[#list+1]={h=code(p.hash),v=code(p.variant or 0),c=key}
    end
    for _,p in ipairs(body) do normal[#normal+1]=p end
    local o=F.validate({v=2,model=model,items=normal},model)
    if o then return o,map end
end
local function read(ped,model)
    return snapshot(model,F.reader.live(ped,tonumber(model)))
end
function F.capture(ped,model,valid)
    if not F.enabled() or not GetPlayerOutfitNow or not model then return end
    local prev
    for i=1,7 do
        if not current(ped,model,valid) then return end
        local o,map=read(ped,model)
        if o and prev and F.reader.equal(prev,map) then return o end
        prev=map
        Wait(120)
    end
end
local function write(o)
    if not SetPlayerOutfit or #o.items>64 then return false end
    local ids,vs={},{}
    -- A haircut can reset its dye. Submit the cut before the colour even
    -- when the dye was inherited from the original model.
    local cut,dye
    for i,p in ipairs(o.items) do
        ids[i],vs[i]=tonumber(p.h,16),tonumber(p.v,16)
        if p.c=='864B03AE' then cut=i elseif p.c=='83BC550A' then dye=i end
    end
    if cut and dye and dye<cut then
        ids[cut],ids[dye]=ids[dye],ids[cut]
        vs[cut],vs[dye]=vs[dye],vs[cut]
    end
    local ok,accepted=pcall(SetPlayerOutfit,ids,vs)
    return ok and accepted
end
local function same(a,b)
    return a==b or (a and b and a.hash==b.hash and
        (a.variant==b.variant or ((a.variant==0 or a.variant==0x44E21C90) and (b.variant==0 or b.variant==0x44E21C90))))
end
-- The engine can report extra cosmetic components. Every requested hash,
-- style and body part still has to match, and explicit removals must hold.
local function loaded(want,map,wear)
    if not map then return false end
    for c,p in pairs(want) do if not same(p,map[c]) then return false end end
    for k,id in pairs(wear or {}) do
        local c=id=='off' and BMConfig.removalSlot(k)
        if c and map[c] then return false end
    end
    for c in pairs(map) do
        if not want[c] and BMConfig.removable[code(c)] then return false end
    end
    return true
end
-- Components are additional evidence only. Track exact anatomy the model
-- exposed before the edit, never assume that every build reports every mesh.
local function bodyComponents(body,trackHair)
    if not GetPlayerOutfitComponents then return end
    local ok,rows=pcall(GetPlayerOutfitComponents)
    if not ok or type(rows)~='table' then return end
    local seen={}
    for _,p in ipairs(rows) do
        local c=math.tointeger(p.category or 0)
        c=c and c & 0xffffffff
        if body[c] and (F.identitySlots[code(c)] or (trackHair and c==0x864B03AE))
            and body[c].hash==p.hash then seen[c]=true end
    end
    return seen
end
local function intact(want,map,components)
    for key in pairs(F.identitySlots) do
        local c=tonumber(key,16)
        if want[c] and not same(want[c],map[c]) then return false end
    end
    if components and next(components) then
        local now=bodyComponents(want,components[0x864B03AE])
        for c in pairs(components) do if not now or not now[c] then return false end end
    end
    return true
end
local function verify(ped,o,touched,valid,wear,components)
    local want=parts(o)
    local good,last,previous,bodyOK=0,nil,nil,nil
    local latest
    local deadline=GetGameTimer()+(touched and 1500 or 1800)
    repeat
        Wait(120)
        if not current(ped,o.model,valid) then return false end
        local map,observed
        if touched then
            -- Verify changed slots and the original anatomy on the same live read.
            local ok,rows=pcall(GetPlayerOutfitNow)
            if ok and type(rows)=='table' and #rows>0 and #rows<=64 then
                map={}
                for _,row in ipairs(rows) do
                    local c=math.tointeger(row.category or 0)
                    if c and c~=0 then c=c & 0xffffffff else c=F.slot(row.hash,F.catalogue[row.hash]) end
                    if c and c~=0 then
                        if map[c]~=nil then map[c]=false
                        else map[c]={hash=row.hash,variant=row.variant or 0} end
                    end
                end
                observed=snapshot(o.model,rows,map)
            end
        else
            observed,map=read(ped,o.model)
        end
        latest=map
        if map then
            local match=true
            if touched then
                for c in pairs(touched) do if not same(want[c],map[c]) then match=false break end end
            elseif wear then
                match=loaded(want,map,wear)
                if last and not F.reader.equal(last,map) then good=0 end
                last=map
            else match=F.reader.equal(want,map) end
            if touched or components then
                bodyOK=intact(want,map,components)
                match=match and bodyOK
            end
            good=match and good+1 or 0
            if good>=2 then
                -- Confirmation of one slot may succeed even when another streamed
                -- component is missing. Cache only two matching full live reads.
                if observed and previous and F.reader.equal(previous,map) then return true,observed end
                return true
            end
            previous=observed and map or nil
        else good,previous=0,nil end
    until GetGameTimer()>=deadline
    local function describe(p)
        if p==false then return 'duplicate' end
        return p and (code(p.hash)..'/'..code(p.variant or 0)) or 'missing'
    end
    local issue=latest and 'unstable reads or changed components' or 'no live read'
    if latest then
        local function mismatch(c)
            if not same(want[c],latest[c]) then
                issue=('slot=%s expected=%s observed=%s'):format(code(c),describe(want[c]),describe(latest[c]))
                return true
            end
        end
        for c in pairs(touched or want) do if mismatch(c) then break end end
        if bodyOK==false then
            for k in pairs(F.identitySlots) do if want[tonumber(k,16)] and mismatch(tonumber(k,16)) then break end end
        end
    end
    trace(('[BM3] verification timeout identity=%s %s'):format(tostring(bodyOK),issue))
    return false,nil,bodyOK==false
end
-- Earlier saves already record category + item + variant in their style keys.
-- Use these only to plan a request. Only live readback can become a saved snapshot.
function F.fromStyles(preset,data)
    if type(data.styles)~='table' then return end
    local keys,body={},{}
    for key,v in pairs(data.styles) do
        if type(key)~='string' or #key~=17 or not key:match('^s%x+$') then return end
        local c,h=key:sub(2,9),key:sub(10)
        if (data.wear or {})['off:'..c]~='off' then
            local list=F.body[c] and body or keys
            list[#list+1]={h=h,c=c,v=v}
        end
    end
    if #body~=4 then return end
    -- Skip incomplete or mismatched private variants before a whole-outfit write.
    for _,p in ipairs(keys) do
        local i=(BMConfig.npcPieces or {})[p.h]
        if i and (p.c~=i.category or not (i.variants[p.v] or
            (p.v=='00000000' and i.variants['44E21C90']))) then return end
    end
    table.sort(keys,function(a,b)return a.c<b.c end)
    for _,p in ipairs(body) do keys[#keys+1]=p end
    return F.validate({v=2,model=preset.model,items=keys},preset.model,data.wear,data.styles)
end
-- A matching model already has its face and rig. Only change the small
-- set of differing wardrobe slots on that ped. Never remove an unknown part.
local function garmentDelta(live,want)
    if not live or not SetPlayerOutfitPiece then return end
    local changes={}
    local function add(c,p,remove)
        if not BMConfig.removable[code(c)] or F.identitySlots[code(c)] or #changes>=3 then return false end
        changes[#changes+1]={part=p,remove=remove}
        return true
    end
    for c,p in pairs(live) do
        if not want[c] and BMConfig.removable[code(c)] and not add(c,p,true) then return end
    end
    for c,p in pairs(want) do
        if not same(live[c],p) and not add(c,p,false) then return end
    end
    if #changes>0 then return changes end
end
local blocked={}
function F.replay(ped,preset,data,valid)
    local o=F.validate(data.outfit,preset.model,data.wear,data.styles)
    if not o and not data.outfit then o=F.fromStyles(preset,data) end
    if not SetPlayerOutfit or not GetPlayerOutfitNow then return end
    local baseline
    if not o and not data.outfit then
        o,baseline=F.assemble(ped,preset,data,valid)
        if o and o==baseline then return o end
    end
    if not o then return end
    local key=data.citizen_id and ('bm3_skip_%s'):format(data.citizen_id)
    local tag=tostring(data.revision)..'/'..o.model
    if key and (blocked[key]==tag or (GetResourceKvpString and GetResourceKvpString(key)==tag)) then return end
    local start=GetGameTimer()
    local original,live
    if baseline then original,live=baseline,parts(baseline) else original,live=read(ped,o.model) end
    if not live then
        Wait(110)
        if not current(ped,o.model,valid) then return end
        original,live=read(ped,o.model)
    end
    local want=parts(o)
    if loaded(want,live,data.wear) then
        trace('[BM3] Already wearing saved outfit, skipped replay')
        return original
    end
    local delta=original and garmentDelta(live,want)
    local components=delta and bodyComponents(live,true)
    local accepted=false
    for attempt=1,2 do
        if not current(ped,o.model,valid) then return end
        local started
        if attempt==1 and delta then
            for index,edit in ipairs(delta) do
                if index>1 then Wait(120) end
                if not current(ped,o.model,valid) then return end
                started=requestPiece(ped,o.model,valid,edit.part.hash,edit.part.variant,edit.remove)
                if not started then break end
                accepted=true
            end
        else
            started=write(o)
        end
        accepted=accepted or started
        local verified,observed
        if started then verified,observed=verify(ped,o,nil,valid,data.wear or {},components) end
        if verified then
            trace(('[BM3] snapshot verified attempt=%d elapsed=%dms garmentWrites=%d'):format(attempt,GetGameTimer()-start,attempt==1 and delta and #delta or 0))
            return observed
        end
        Wait(120)
    end
    if current(ped,o.model,valid) and key then
        blocked[key]=tag
        if SetResourceKvp then SetResourceKvp(key,tag) end
    end
    if accepted and original and current(ped,o.model,valid) then
        local _,live=read(ped,o.model)
        if not live or not F.reader.equal(parts(original),live) then
            if write(original) then verify(ped,original,nil,valid) end
        end
    end
    trace('[BM3] Snapshot failed twice, using saved clothing path')
end

-- Compare only components actually exposed by this ped before teleporting.
-- Some models report an outfit slot without a corresponding mesh.
function F.stageComponents(o)
    if not o then return end
    local want=parts(o)
    local seen=bodyComponents(want,true)
    if seen and next(seen) then return seen end
end

-- Never learn a new appearance from a randomised spawn. Use the saved
-- snapshot, or reconstruct a legacy one only from recorded styles.
function F.checkSpawn(ped,preset,look,valid,components)
    local o=F.validate(look.outfit,preset.model,look.wear,look.styles) or F.fromStyles(preset,look)
    if not o then return nil,'no saved snapshot' end
    local want,wear=parts(o),look.wear or {}
    local function active() return current(ped,preset.model,valid) end
    local live
    for i=1,3 do
        if not active() then return nil,'cancelled' end
        local _,map=F.reader.live(ped,tonumber(preset.model),true)
        if map and loaded(want,map,wear) and intact(want,map,components) then return true,'matched' end
        if live and map and F.reader.equal(live,map) then break end
        live=map
        if i==3 then return nil,'unstable outfit' end
        Wait(150)
    end
    if not active() then return nil,'cancelled' end
    if loaded(want,live,wear) and components and RebuildPlayerOutfit then
        local ran,started=pcall(RebuildPlayerOutfit)
        if ran and started and verify(ped,o,nil,valid,wear,components) then return true,'rebuild' end
        if not active() then return nil,'cancelled' end
    end
    local changes=garmentDelta(live,want)
    if changes then
        local accepted=true
        for i,change in ipairs(changes) do
            if i>1 then Wait(120) end
            if not requestPiece(ped,preset.model,valid,change.part.hash,change.part.variant,change.remove) then
                accepted=false
                break
            end
        end
        if accepted and verify(ped,o,nil,valid,wear,components) then return true,'pieces' end
    end
    -- Body slots cannot safely be edited individually. One verified bulk
    -- replay also covers a failed piece request. Never repeat on a timer.
    if not active() then return nil,'cancelled' end
    if write(o) and verify(ped,o,nil,valid,wear,components) then return true,'snapshot' end
    return false,'could not verify repair'
end

-- Resolve metadata before planning. plan() itself has no game calls.
-- Use both the native layer and the catalogue selection key. A single
-- selection can move between different native categories on different models.
local function layer(p)
    local c=tonumber(p.c,16)
    local item=F.catalogue[tonumber(p.h,16)]
    if BMConfig.fullOutfitSlots[p.c] or (item and item.slot=='Dresses') then return 'Dress' end
    return (item and BMConfig.clothingLayer(item)) or F.layers[c] or p.c
end
local function selection(p)
    local item=F.catalogue[tonumber(p.h,16)]
    return item and item.group~='Tattoos' and item.slot or p.c
end
local function onePiece(p)
    local item=F.catalogue[tonumber(p.h,16)]
    if item and item.slot=='Dresses' and item.group then return item.group=='One-pieces' end
    return p.c~='E067789F'
end
local function vest(p)
    return selection(p)=='Vests' or p.c=='485EE834' or p.c=='AC641C9A'
end
function F.plan(base,edits)
    local list,drop,chosen,keys={},{},{},{}
    local slots,occupied,displaced={}, {}, {}
    local dress,split,hasVest=nil,false,false
    local function overlaps(p,l)
        if l=='Dress' then return split or (hasVest and onePiece(p)) end
        return dress and BMConfig.spans(onePiece(dress),l,vest(p))
    end
    -- Edits are ordered oldest to newest. Walk backwards so a displaced
    -- piece cannot itself knock out a compatible earlier selection.
    for i=#edits,1,-1 do
        local e=edits[i]
        if F.identitySlots[e.c] then return nil,nil,'This slot belongs to the character body.' end
        drop[e.c]=true
        if e.h then
            local l,k=layer(e),selection(e)
            local conflict=occupied[e.c] or chosen[l] or slots[k] or overlaps(e,l)
            if conflict then
                displaced[e.h]=e.c
            else
                slots[k],occupied[e.c],chosen[l]=true,true,true
                if l=='Dress' then dress=e end
                split=split or BMConfig.spans(false,l,false)
                hasVest=hasVest or vest(e)
                table.insert(keys,1,e)
            end
        end
    end
    for _,p in ipairs(base.items) do
        local displaced=overlaps(p,layer(p))
        if not F.identitySlots[p.c] and not drop[p.c] and not chosen[layer(p)] and not slots[selection(p)] and not displaced then
            list[#list+1]=p
        end
    end
    for _,p in ipairs(keys) do list[#list+1]=p end
    for _,p in ipairs(base.items) do if F.identitySlots[p.c] then list[#list+1]=p end end
    return F.validate({v=2,model=base.model,items=list},base.model),displaced
end

-- A missing native category can be resolved after the first piece request.
-- Only use an actual live category, never a retail subcategory or guessed slot.
local function discover(ped,model,h,variant,s)
    local function valid()return state==s end
    if not SetPlayerOutfitPiece then return end
    local accepted,reason=requestPiece(ped,model,valid,h,tonumber(variant,16),false)
    if not accepted then return nil,reason end
    s.probed=true
    for i=1,10 do
        Wait(120)
        if not current(ped,model,valid) then return end
        local live,rows=pcall(GetPlayerOutfitNow)
        if live and type(rows)=='table' then
            for _,p in ipairs(rows) do
                if p.hash==h and math.tointeger(p.category or 0) and (p.category or 0)~=0 then
                    local slot=p.category & 0xffffffff
                    if not F.identitySlots[code(slot)] then
                        F.index[h]=slot
                        return slot
                    end
                end
            end
        end
    end
end
local function resolve(ped,preset,data,s)
    local base=s.base
    local edits,active={},{}
    local order={}
    for i,id in ipairs(data.selectionOrder or {}) do order[id]=i end
    local stylesById={}
    for key in pairs(data.styles or {}) do
        if #key==17 and key:sub(1,1)=='s' then stylesById[key:sub(10)]=key:sub(2,9) end
    end
    local prior={}
    for _,p in ipairs(s.desired.items) do prior[p.h]=p end
    for k,id in pairs(data.wear or {}) do
        if id=='off' then
            local c=BMConfig.removalSlot(k)
            if not c then return nil,'This layer cannot be removed.' end
            edits[#edits+1]={c=code(c)}
        else
            local h=tonumber(id,16)
            local item=F.catalogue[h]
            if not item then return nil,'Unknown clothing item.' end
            if item.slot~=k and item.group~='Tattoos' then return nil,'Wrong clothing slot.' end
            if item.sex and item.sex~=0 and item.sex~=(preset.group=='Men' and 1 or 2) then
                return nil,'This garment is for another body type.'
            end
            local old=prior[id]
            if not s.loading and not old and item.group=='Tattoos' and s.wear[k]==id then
                -- Unreported ink is not a new selection.
                goto continue
            end
            local slot=old and tonumber(old.c,16) or F.slot(h,item)
            if slot==0 then slot=tonumber(item.category or item.nativeSlot or stylesById[id] or '',16) or 0 end
            if slot==0 then
                if s.loading and item.group=='Tattoos' then goto continue end
                if s.loading then return end
                local reason
                slot,reason=discover(ped,preset.model,h,item.uniformVariant or item.variant or '44E21C90',s)
                if not slot then return nil,reason or 'The game could not resolve '..(item.label or id)..'.' end
            end
            local c=code(slot)
            if F.identitySlots[c] then return nil,'This slot belongs to the character body.' end
            local variant=(data.styles or {})['s'..c..id] or (old and old.v) or item.uniformVariant or item.variant or '44E21C90'
            if item.sourceModel and not item.variants[variant] then
                if variant=='00000000' and item.variants['44E21C90'] then variant='44E21C90'
                else return nil,'Unknown NPC style for '..(item.label or id)..'.' end
            end
            active[c]=true
            edits[#edits+1]={c=c,h=id,v=variant}
        end
        ::continue::
    end
    if s.loading then
        for name,c in pairs({Hair='864B03AE',['Hair colour']='83BC550A'}) do
            local value=(data.hair or {})[name]
            if value and not active[c] then
                local id=value:sub(1,8)
                if not prior[id] and F.slot(tonumber(id,16),F.catalogue[tonumber(id,16)])~=tonumber(c,16) then return end
                edits[#edits+1]={c=c,h=id,v=value:sub(9)}
            end
        end
    end
    local function rank(e)
        if not e.h then return -2 end
        return order[e.h] or (prior[e.h] and -1 or 0)
    end
    table.sort(edits,function(a,b)
        local x,y=rank(a),rank(b)
        if x~=y then return x<y end
        if a.c~=b.c then return a.c<b.c end
        return (a.h or '')<(b.h or '')
    end)
    local desired,displaced,err=F.plan(base,edits)
    if not desired then return nil,err or 'Could not build a complete outfit.' end
    local wear={}
    for k,id in pairs(data.wear or {}) do
        if not displaced[id] then wear[k]=id end
    end
    -- A removed costume can be part of the preset even when wear.Dresses is empty.
    local visible=parts(desired)
    for _,p in ipairs(s.desired.items) do
        if layer(p)=='Dress' and not visible[tonumber(p.c,16)] and BMConfig.removable[p.c] then
            wear['off:'..p.c]='off'
        end
    end
    for _,p in ipairs(desired.items) do wear['off:'..p.c]=nil end
    for i,p in ipairs(desired.items) do
        local v=(data.styles or {})['s'..p.c..p.h]
        if v and v~=p.v and not F.identitySlots[p.c] then
            desired.items[i]={h=p.h,v=v,c=p.c}
        end
    end
    if not F.validate(desired,preset.model,wear) then return nil,'The saved selection could not be reconciled.' end
    -- The NUI saves appliedWear after confirmation, including automatic swaps.
    return desired,nil,wear
end
-- First use, incomplete legacy saves and brand new presets all use the
-- same planner as edits. Resolve against the model's own stable live outfit.
function F.assemble(ped,preset,data,valid)
    local base=F.capture(ped,preset.model,valid)
    if not base then return end
    local planned,_,wear=resolve(ped,preset,data,{base=base,desired=base,wear=data.wear or {},loading=true})
    if planned and wear then data.wear=wear end
    if planned and F.reader.equal(parts(base),parts(planned)) then return base,base end
    return planned,base
end
function F.clear() state=nil F.staged=nil F.entryComponents=nil end
function F.begin(ped,preset,data,o)
    state=nil
    if not o then return end
    local selected={}
    for _,id in pairs(data.wear or {}) do selected[id]=true end
    local base={v=2,model=o.model,items={}}
    for _,p in ipairs(o.items) do
        if not selected[p.h] or F.identitySlots[p.c] then base.items[#base.items+1]=p end
    end
    state={ped=ped,model=preset.model,base=base,reset=o,desired=o,wear=data.wear or {}}
    local map=parts(o)
    state.components=bodyComponents(map,false)
    return F.hair(map),F.styles(map)
end
function F.forSave(ped,model,data)
    if not model or not F.enabled() or not GetPlayerOutfitNow then return end
    local s=state
    if s and (s.ped~=ped or s.model~=model) then return end
    local expected=s and parts(s.desired)
    local previous
    -- A queued edit may still evict a default garment after its first confirmation.
    -- Require two complete live reads even when the last preview was recent.
    for i=1,9 do
        if state~=s or not current(ped,model) then return end
        local o,map=read(ped,model)
        if o and (BMConfig.fastLoad~=true or F.hasSkin(o)) and F.validate(o,model,data.wear,data.styles)
            and (not expected or (loaded(expected,map,data.wear) and intact(expected,map,s.components))) then
            if previous and F.reader.equal(previous,map) then return o end
            previous=map
        else
            previous=nil
        end
        if i<9 then Wait(150) end
    end
end
-- Only dislodge an unchanged old garment that the plan is replacing.
-- A delayed write, a new model or a different live item must never be stripped.
local function pieceEdit(ped,model,valid,before,after,touched,o,first)
    if not SetPlayerOutfitPiece then return write(o) end
    local ok,rows=pcall(GetPlayerOutfitNow)
    if not ok or type(rows)~='table' then
        Wait(120)
        if not current(ped,model,valid) then return false end
        ok,rows=pcall(GetPlayerOutfitNow)
        if not ok or type(rows)~='table' then return false end
    end
    local removed=false
    for _,p in ipairs(rows) do
        local c=math.tointeger(p.category or 0)
        c=c and c & 0xffffffff
        if touched[c] and before[c] and same(before[c],p)
            and (not after[c] or (not first and after[c].hash~=p.hash))
            and BMConfig.removable[code(c)] and not F.identitySlots[code(c)] then
            if not current(ped,model,valid) then return false end
            local done,reason=requestPiece(ped,model,valid,p.hash,p.variant or 0,true)
            if not done then return false,reason,removed end
            removed=true
            Wait(120)
        end
    end
    if not current(ped,model,valid) then return false end
    local applied=false
    local function put(c)
        local p=after[c]
        return requestPiece(ped,model,valid,p.hash,p.variant,false)
    end
    for _,item in ipairs(o.items) do
        local c=tonumber(item.c,16)
        if touched[c] and c~=0x83BC550A and not F.identitySlots[item.c] then
            if applied then Wait(120) end
            if not current(ped,model,valid) then return false end
            local done,reason=put(c)
            if not done then return false,reason,removed or applied end
            applied=true
        end
    end
    if touched[0x83BC550A] and after[0x83BC550A] then
        if applied then Wait(120) end
        if not current(ped,model,valid) then return false end
        if not put(0x83BC550A) then return write(o) end
        applied=true
    end
    return applied or removed
end
function F.edit(ped,preset,data)
    local s=state
    if not s or s.ped~=ped or s.model~=preset.model or not GetPlayerOutfitNow then return end
    local function valid()return state==s end
    local o,err,resolved
    local components=bodyComponents(parts(s.desired),true)
    s.probed=false
    if data.reset and F.validate(s.reset,preset.model,data.wear,data.styles) then o=s.reset else o,err,resolved=resolve(ped,preset,data,s) end
    if not o then
        if s.probed and current(ped,s.model,valid) then
            if not write(s.desired) or not verify(ped,s.desired,nil,valid,nil,components) then
                if state==s then state=nil end
                return false,'Could not verify the previous look. Reload the preview.'
            end
        end
        trace('[BM3] Preview plan deferred: '..tostring(err or 'unresolved layer'))
        return false,err or 'Unable to preview this selection.',true
    end
    local function confirm()
        if resolved then
            for key in pairs(data.wear) do if not resolved[key] then data.wear[key]=nil end end
            for key,value in pairs(resolved) do data.wear[key]=value end
        end
        s.wear=data.wear
    end
    local before,after=parts(s.desired),parts(o)
    local touched,count={},0
    local function touch(c)
        if not same(before[c],after[c]) and not touched[c] then
            touched[c],count=true,count+1
        end
    end
    for c in pairs(before) do touch(c) end
    for c in pairs(after) do touch(c) end
    -- A successful native call can evict a compatible layer. Do not save
    -- that partial result. Verify retained garments without rewriting them
    -- individually on the retry.
    local verifySlots={}
    for c in pairs(touched) do verifySlots[c]=true end
    for c,p in pairs(after) do
        local item=F.catalogue[p.hash]
        if BMConfig.removable[code(c)] or BMConfig.underwearSlots[code(c)]
            or (item and BMConfig.clothingLayer(item)) then verifySlots[c]=true end
    end
    if touched[0x864B03AE] and components then components[0x864B03AE]=nil end
    for _,c in ipairs({0x864B03AE,0x83BC550A}) do
        if after[c] then verifySlots[c]=true end
    end
    if touched[0x864B03AE] or touched[0x83BC550A] then
        for _,c in ipairs({0x864B03AE,0x83BC550A}) do
            if after[c] then touched[c],verifySlots[c]=true,true end
        end
    end
    if count>0 or data.reset or s.probed then
        local bodyLost,changed,failure=false,s.probed,nil
        -- Prefer garment-only edits for clothing swaps. The snapshot still
        -- defines the exact result and is the fallback on unsupported clients.
        local direct=count>0 and not data.reset and type(SetPlayerOutfitPiece)=='function'
        for c in pairs(touched) do
            if not BMConfig.removable[code(c)] or F.identitySlots[code(c)] then direct=false end
        end
        for attempt=1,2 do
            if not current(ped,s.model,valid) then return false,'Character changed.',true end
            local accepted,partial
            if attempt==1 and s.probed and count==1 and not data.reset then
                accepted=true
            elseif attempt==1 and direct and count==1 then
                local c=next(touched)
                local p=after[c] or before[c]
                accepted,failure=requestPiece(ped,s.model,valid,p.hash,p.variant,not after[c])
            elseif attempt==1 and direct then
                accepted,failure,partial=pieceEdit(ped,s.model,valid,before,after,touched,o,true)
            elseif attempt==2 and not direct and not data.reset and not bodyLost and not s.probed then
                accepted,failure,partial=pieceEdit(ped,s.model,valid,before,after,touched,o,false)
            else
                accepted=write(o)
            end
            changed=changed or accepted or partial
            if failure then
                if not changed then return false,failure,true end
                break -- A partial swap must restore its original garments.
            end
            local ok,live
            if accepted then ok,live,bodyLost=verify(ped,o,not data.reset and verifySlots or nil,valid,nil,components) end
            if ok then
                confirm()
                if live and F.validate(live,s.model,data.wear) and loaded(after,parts(live),data.wear) then
                    o,after=live,parts(live)
                end
                s.desired=o
                return true,nil,nil,nil,F.hair(after),F.styles(after)
            end
            if attempt==1 then Wait(120) end
        end
        if not changed then return false,'VI:MP declined the outfit request.',true end
        if not current(ped,s.model,valid) then return false,'Character changed.',true end
        do
            if not write(s.desired) or not verify(ped,s.desired,nil,valid,nil,components) then
                -- Never adopt a damaged live read as the next character baseline.
                if state==s then state=nil end
                return false,'Could not verify the previous look. Reload the preview.'
            end
        end
        if failure then return false,failure..' Previous look restored.',true end
        if bodyLost then return false,'The fit changed your body. Previous look restored.',true end
        trace('[BM3] Edit did not settle after retry')
        return false,'That change did not settle. Try another piece.',true
    end
    confirm()
    return true,nil,nil,nil,F.hair(after),F.styles(after)
end

-- Run after streaming clothing in a debug session. Output can be imported offline.
if not BMConfig.debug then return end
RegisterCommand('bm3slots',function()
    if not BMConfig.debug or not F.enabled() or not F.catalogue or F.scanning then return end
    F.scanning=true
    CreateThread(function()
        local count,missing=0,0
        for hash in pairs(F.catalogue) do
            local c=F.index[hash] or F.slot(hash)
            if c and c~=0 then
                trace(('[BM3 slot] %08X=%08X'):format(hash,c))
                count=count+1
            else missing=missing+1 end
            if (count+missing)%24==0 then Wait(0) end
        end
        trace(('[BM3] Slots resolved=%d missing=%d'):format(count,missing))
        F.scanning=nil
    end)
end,false)
