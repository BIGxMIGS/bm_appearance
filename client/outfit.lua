-- BM 4. One owner per local ped. Model assets, wardrobe and render evidence
-- are separate. Never replace the inventory with just the changed pieces.
local A=BMOutfit
local editor,serial=nil,0
local function hex(n) return ('%08X'):format(n & 0xffffffff) end
local function job(p,m,valid)
    serial=serial+1
    local token=serial
    return function()
        return token==serial and PlayerPedId()==p and GetEntityModel(p)==tonumber(m)
            and (not valid or valid())
    end
end
local function row(c,h,v) return {c=c,h=h,v=v or '00000000'} end
local function map(o)
    local t={}
    for _,r in ipairs(o.items) do t[r.c]=r end
    return t
end
local function signature(o)
    local s={o.model}
    for _,r in ipairs(o.items) do s[#s+1]=r.c..r.h..r.v end
    table.sort(s)
    return table.concat(s)
end
local function numeric(o)
    local result={}
    for _,r in ipairs(o.items) do
        result[tonumber(r.c,16)]={hash=tonumber(r.h,16),variant=tonumber(r.v,16)}
    end
    return result
end
local function frame(p,m,partial)
    local rows,index,reason=A.reader.live(p,tonumber(m),true)
    if reason=='busy' then
        Wait(115)
        rows,index=A.reader.live(p,tonumber(m),true)
    end
    if not rows or not index then A.issue={reason="reader"} return end
    local lookup={}
    for c,x in pairs(index) do
        if not x or c==0 or lookup[x.hash] then return end
        lookup[x.hash]=hex(c)
    end
    -- Uncatalogued assets sometimes have no category in the worn-item
    -- reader. Use only a unique component match, keeping the worn variant.
    local components
    local out,body={},{}
    for _,x in ipairs(rows) do
        local c=lookup[x.hash]
        if not c and GetPlayerOutfitComponents then
            if not components then
                local ok,list=pcall(GetPlayerOutfitComponents)
                if not ok or type(list)~='table' then return end
                components={}
                for _,part in ipairs(list) do
                    if part.hash and part.category and part.category~=0 then
                        local k=hex(part.category)
                        if components[part.hash]==nil then components[part.hash]=k
                        elseif components[part.hash]~=k then components[part.hash]=false end
                    end
                end
            end
            c=components[x.hash]
        end
        if not c then return end
        local into=A.identitySlots[c] and body or out
        into[#into+1]=row(c,hex(x.hash),hex(x.variant or 0))
    end
    for _,x in ipairs(body) do out[#out+1]=x end
    local result={model=m,v=2,items=out}
    if partial then return result end
    return A.validate(result,m)
end
local samples=setmetatable({},{__mode='k'})
local function meshes(o)
    if samples[o] then return samples[o] end
    if not GetPlayerOutfitComponents then return end
    local ok,list,reason=pcall(GetPlayerOutfitComponents)
    if reason=='busy' then
        Wait(115)
        ok,list,reason=pcall(GetPlayerOutfitComponents)
        if reason=='busy' then return {} end
    end
    if not ok or type(list)~='table' then return end
    local found,expected={},map(o)
    for _,x in ipairs(list) do
        local c=hex(x.category or 0)
        if expected[c] and expected[c].h==hex(x.hash or 0) then found[tonumber(c,16)]=true end
    end
    samples[o]=found
    return found
end
function A.stageComponents(o)
    if not o then return end
    local required={}
    for c in pairs(meshes(o) or {}) do
        if A.body[hex(c)] then required[c]=true end
    end
    return required
end
local function visible(o,required)
    local seen=meshes(o)
    if not seen then return not GetPlayerOutfitComponents and (not required or not next(required)) end
    local function absent(c)
        local r=map(o)[hex(c)]
        A.issue={reason='component',c=hex(c),h=r and r.h,v=r and r.v}
        return false
    end
    if not seen[0x378AD10C] then return absent(0x378AD10C) end
    for _,r in ipairs(o.items) do
        if BMConfig.removable[r.c] and not seen[tonumber(r.c,16)] then return absent(tonumber(r.c,16)) end
    end
    for c in pairs(required or {}) do if not seen[c] then return absent(c) end end
    return true
end
local function identical(a,b)
    if not a or not b or a.h~=b.h then return false end
    return a.v==b.v or (a.v=='00000000' or a.v=='44E21C90') and (b.v=='00000000' or b.v=='44E21C90')
end
function A.report(stage,preset,data,reason)
    if not TriggerServerEvent then return end
    local item=(data.wear or {}).Shirts
    local variant=item and (data.styles or {})['s1B3E549C'..item]
    local r=A.issue
    pcall(TriggerServerEvent,'bm_appearance:fault',stage,(preset.model or ''):gsub('^0x',''),
        r and r.c or (item and '1B3E549C' or '-'),r and r.h or item or '-',r and r.v or variant or '-',
        reason or (r and r.reason) or 'restore')
end
local function matches(o,target)
    local found=map(o)
    for _,r in ipairs(target.items) do
        if not identical(found[r.c],r) then
            A.issue={c=r.c,h=r.h,v=r.v,reason=found[r.c] and 'variant' or 'missing'}
            return false
        end
        found[r.c]=nil
    end
    for c in pairs(found) do if BMConfig.removable[c] then return false end end
    return true
end
local function settle(p,m,alive,timeout,target,evidence)
    local deadline,last=GetGameTimer()+timeout
    repeat
        if not alive() then return end
        local o=frame(p,m)
        if o and (not target or matches(o,target)) and visible(o,evidence) then
            local key=signature(o)
            if key==last and alive() then return o end
            last=key
        else last=nil end
        Wait(120)
    until GetGameTimer()>deadline
end
function A.capture(p,m,valid)
    return settle(p,m,job(p,m,valid),1800)
end
local function submit(alive,fn,...)
    if not fn then return false,'unsupported' end
    local stop=GetGameTimer()+1200
    while alive() do
        local ok,sent,reason=pcall(fn,...)
        if ok and sent then return true end
        if not ok or reason~='busy' or GetGameTimer()>=stop then return false,reason or 'refused' end
        Wait(60)
    end
    return false,'cancelled'
end
local function piece(alive,r,remove)
    return submit(alive,SetPlayerOutfitPiece,tonumber(r.h,16),tonumber(r.v,16),remove)
end
-- Capture while the ped is still wearing its own asset. Store this independently
-- of the final item rows so later edits never become a replacement base.
local function refKey(o)
    local key='bm5-'..o.model
    local t=map(o)
    for _,c in ipairs({'378AD10C','EA24B45E','3817131D','44925BFD','2B7F9BC8'}) do
        if t[c] then key=key..t[c].h..t[c].v end
    end
    return key
end
local function cached(o)
    if o.refs and A.validRefs(o.refs,o.model) then return o.refs end
    if not GetResourceKvpString then return end
    local ok,t=pcall(GetResourceKvpString,refKey(o))
    if ok and A.validRefs(t,o.model) then return t end
end
local function remember(o)
    if o.refs and SetResourceKvp then pcall(SetResourceKvp,refKey(o),o.refs) end
end
local function captureBase(o,alive)
    if not o then return end
    if GetPlayerOutfitRefs then
        for i=1,3 do
            if not alive() then return end
            local ok,t,why=pcall(GetPlayerOutfitRefs)
            if ok and A.validRefs(t,o.model) then o.refs=t remember(o) return end
            if not ok or (why~='busy' and why~='no outfit refs') then break end
            if i<3 then Wait(150) end
        end
    end
    o.refs=cached(o)
end
local function restoreBase(target,alive)
    local token=cached(target)
    if not token or not SetPlayerOutfitRefs or not GetPlayerOutfitRefsState then return false end
    if GetPlayerModelChangeState and GetPlayerModelChangeState()~=2 then return false end
    if not submit(alive,SetPlayerOutfitRefs,token) then return false end
    local untilTime=GetGameTimer()+15500
    repeat
        Wait(100)
        if not alive() then return end
        local state=GetPlayerOutfitRefsState()
        if state==2 then return true end
        if state==-1 then return false end
    until GetGameTimer()>=untilTime
    return nil
end

-- A queued write has not necessarily streamed yet. A failed read never proves removal.
local function change(p,m,alive,r,remove)
    local sent,why=piece(alive,r,remove)
    if not sent then return false,why end
    local deadline=GetGameTimer()+8400
    repeat
        Wait(120)
        if not alive() then return false,'cancelled' end
        local o=frame(p,m,true)
        if o and #o.items>0 then
            local actual=map(o)[r.c]
            if remove then
                if not actual or actual.h~=r.h then return true end
            elseif identical(actual,r) then return true end
        end
    until GetGameTimer()>=deadline
    A.issue={reason='missing',c=r.c,h=r.h,v=r.v}
    return false,'Piece did not finish loading.'
end
local function apply(p,source,target,alive,evidence)
    local want,old=map(target),map(frame(p,target.model,true) or source)
    if not alive() then return end
    local required={}
    for c in pairs(evidence or {}) do if want[hex(c)] then required[c]=true end end
    for _,r in ipairs(target.items) do
        if r.rendered and A.body[r.c] then required[tonumber(r.c,16)]=true end
    end
    local m=target.model
    local function read()
        if alive() then return frame(p,m,true) end
    end
    -- Reconcile by native slot. Do not remove the old item from an occupied slot.
    for _,r in ipairs(target.items) do
        if not identical(old[r.c],r) then
            local ok,msg=change(p,m,alive,r,false)
            if not ok then return nil,msg end
        end
    end
    local actual=read()
    if not actual then return end
    for _,r in ipairs(actual.items) do
        if not want[r.c] and BMConfig.removable[r.c] and not A.identitySlots[r.c] then
            local ok,msg=change(p,m,alive,r,true)
            if not ok then return nil,msg end
        end
    end
    -- The plain tucked Cuban shirt can mask the waist despite a successful
    -- item read. Reassert the exact original upper body once after fitting it.
    local top=want['1B3E549C']
    local tuck=top and top.h=='F767B83D' and not identical(old[top.c],top)
        and (top.v=='44E21C90' or top.v=='00000000')
    actual=read()
    if not actual then return end
    local found,seen=map(actual),meshes(actual)
    for _,r in ipairs(target.items) do
        local c=tonumber(r.c,16)
        if not identical(found[r.c],r) or (required[c] and seen and not seen[c])
            or (tuck and r.c=='3817131D') then
            local ok,msg=change(p,m,alive,r,false)
            if not ok then return nil,msg end
            actual=read()
            if not actual then return end
            found,seen=map(actual),meshes(actual)
        end
    end
    local result=settle(p,m,alive,950,target,required)
    if result then result.refs=target.refs or source.refs end
    return result
end
local function transact(p,target,alive,evidence,restore)
    if not alive() then return end
    local m=target.model
    local current=frame(p,m,true)
    if current and matches(current,target) and visible(current,evidence) then
        current.refs=cached(target)
        return current,'matched'
    end
    local loaded=false
    if restore or not current or not A.validate(current,m) then
        loaded=restoreBase(target,alive)
        if loaded==nil or not alive() then return end
        if loaded then
            current=settle(p,m,alive,1800)
            if not current then return end
        end
    end
    if not current then return end
    current.refs=cached(target)
    local result,why=apply(p,current,target,alive,evidence)
    return result,loaded and 'snapshot' or 'pieces',why
end
local function item(x) return (A.catalogue or {})[tonumber(x.h,16)] or {} end
local function family(x)
    local i=item(x)
    if BMConfig.fullOutfitSlots[x.c] or i.slot=='Dresses' then return 'Dress' end
    return BMConfig.clothingLayer(i) or (A.layers or {})[tonumber(x.c,16)] or x.c
end
local function clashes(x,y)
    if x.c==y.c or x.h==y.h or family(x)==family(y) then return true end
    local a,b=item(x),item(y)
    if a.slot and a.slot==b.slot and a.group~='Tattoos' then return true end
    if family(y)=='Dress' then x,y,a,b=y,x,b,a end
    if family(x)~='Dress' then return false end
    local suit=x.c~='E067789F'
    if a.slot=='Dresses' and a.group then suit=a.group=='One-pieces' end
    return BMConfig.spans(suit,family(y),b.slot=='Vests' or y.c=='485EE834' or y.c=='AC641C9A')
end
function A.plan(source,choices)
    local result={items={},v=2,model=source.model,refs=source.refs}
    local excluded,losers={},{}
    local function free(x)
        for _,y in ipairs(result.items) do if clashes(x,y) then return false end end
        return true
    end
    for i=#choices,1,-1 do
        local x=choices[i]
        if A.identitySlots[x.c] then return end
        excluded[x.c]=true
        if x.h then
            if free(x) then table.insert(result.items,1,x) else losers[x.h]=true end
        end
    end
    local defaults={}
    for _,x in ipairs(source.items) do
        if A.identitySlots[x.c] or (not excluded[x.c] and free(x)) then defaults[#defaults+1]=x end
    end
    for _,x in ipairs(defaults) do result.items[#result.items+1]=x end
    return A.validate(result,source.model),losers
end
function A.fromStyles(preset,data)
    local o={v=2,model=preset.model,items={}}
    for k,v in pairs(data.styles or {}) do
        if not k:match('^s%x+$') or #k~=17 then return end
        local c,h=k:sub(2,9),k:sub(10)
        local npc=(BMConfig.npcPieces or {})[h]
        if npc and (npc.category~=c or not (npc.variants[v] or v=='00000000' and npc.variants['44E21C90'])) then return end
        if (data.wear or {})['off:'..c]~='off' then o.items[#o.items+1]=row(c,h,v) end
    end
    table.sort(o.items,function(a,b)return a.c<b.c end)
    return A.validate(o,preset.model,data.wear,data.styles)
end
local function build(p,preset,data,source,last,alive,interactive)
    local choices,priority,ids,known={},{},{},{}
    for i,h in ipairs(data.selectionOrder or {}) do priority[h]=i end
    for _,x in ipairs(last.items) do known[x.h]=x end
    local styles=data.styles or {}
    local wear={}
    for k,h in pairs(data.wear or {}) do
        wear[k]=h
        if h=='off' then
            if not BMConfig.removalSlot(k) then return nil,'Invalid removal.' end
            choices[#choices+1]={c=k:sub(5)}
        else
            local n=tonumber(h,16)
            local desc=A.catalogue[n]
            if not desc or (desc.slot~=k and desc.group~='Tattoos') or
                (desc.sex and desc.sex~=0 and desc.sex~=(preset.group=='Men' and 1 or 2)) then
                return nil,'Choose a compatible garment.'
            end
            local old=known[h]
            local c=old and old.c or hex(A.slot(n,desc) or 0)
            if c=='00000000' then c=desc.category or desc.nativeSlot end
            if not c then
                for key in pairs(styles) do if key:sub(10)==h then c=key:sub(2,9) end end
            end
            local v=old and old.v or desc.uniformVariant or desc.variant or '44E21C90'
            if not c and interactive and desc.group~='Tattoos' then
                local ok,why=piece(alive,row('',h,v),false)
                if not ok then return nil,why end
                for i=1,15 do
                    Wait(120)
                    if not alive() then return end
                    local current=frame(p,preset.model)
                    for _,x in ipairs(current and current.items or {}) do
                        if x.h==h and not A.identitySlots[x.c] then c=x.c A.index[n]=tonumber(c,16) end
                    end
                    if c then break end
                end
            end
            if c then
                v=styles['s'..c..h] or v
                if desc.sourceModel and not desc.variants[v] then
                    if v=='00000000' and desc.variants['44E21C90'] then v='44E21C90' else return nil,'Unknown style.' end
                end
                choices[#choices+1]=row(c,h,v)
                ids[c]=true
            elseif desc.group~='Tattoos' then return nil,'Garment slot unavailable.' end
        end
    end
    if not interactive then
        for k,c in pairs({Hair='864B03AE',['Hair colour']='83BC550A'}) do
            local v=(data.hair or {})[k]
            if v and not ids[c] then
                local h=v:sub(1,8)
                if not known[h] and A.slot(tonumber(h,16),A.catalogue[tonumber(h,16)])~=tonumber(c,16) then return end
                choices[#choices+1]=row(c,h,v:sub(9))
            end
        end
    end
    local function rank(x) return priority[x.h] or (known[x.h] and -1 or 0) end
    table.sort(choices,function(x,y)
        if rank(x)==rank(y) then return (x.h or '')<(y.h or '') end
        return rank(x)<rank(y)
    end)
    local planned,lost=A.plan(source,choices)
    if not planned then return end
    for k,v in pairs(wear) do if lost[v] then wear[k]=nil end end
    local keep=map(planned)
    for _,x in ipairs(last.items) do
        if not keep[x.c] and family(x)=='Dress' and BMConfig.removable[x.c] then wear['off:'..x.c]='off' end
    end
    for i,x in ipairs(planned.items) do
        wear['off:'..x.c]=nil
        local v=styles['s'..x.c..x.h]
        if v and not A.identitySlots[x.c] then planned.items[i]=row(x.c,x.h,v) end
    end
    return A.validate(planned,preset.model,wear),nil,wear
end
function A.assemble(p,preset,data,valid)
    local alive=job(p,preset.model,valid)
    local origin=settle(p,preset.model,alive,2200)
    captureBase(origin,alive)
    if origin and A.validate(origin,preset.model,data.wear,data.styles) and not next(data.hair or {}) and not next(data.styles or {}) then return origin end
    if origin then return build(p,preset,data,origin,origin,alive,false) end
end
local function saved(preset,data)
    if data.outfit then return A.validate(data.outfit,preset.model,data.wear,data.styles) end
    local legacy=A.fromStyles(preset,data)
    if legacy then
        for _,x in ipairs(legacy.items) do if not A.identitySlots[x.c] then return legacy end end
    end
end
function A.replay(p,preset,data,valid)
    local target=saved(preset,data)
    if not target and data.outfit then return end
    local fresh=not target
    if fresh then target=A.assemble(p,preset,data,valid) end
    if not target then return end
    local alive=job(p,preset.model,valid)
    -- Legacy characters have only item rows. Capture the asset before the
    -- first edit, never after the wardrobe has changed.
    if not fresh and not target.refs and not cached(target) then
        local initial=frame(p,preset.model)
        if initial then
            captureBase(initial,alive)
            if refKey(initial)==refKey(target) then target.refs=initial.refs end
        end
    end
    local required={}
    for _,r in ipairs(target.items) do if r.rendered and A.body[r.c] then required[tonumber(r.c,16)]=true end end
    local restored=transact(p,target,alive,required,not fresh)
    if restored and alive() then return restored end
end
function A.checkSpawn(p,preset,data,valid,evidence)
    local target=saved(preset,data)
    if not target then return end
    local alive=job(p,preset.model,valid)
    local o=frame(p,preset.model)
    local required={}
    for c in pairs(evidence or {}) do required[c]=true end
    for _,r in ipairs(target.items) do if r.rendered and A.body[r.c] then required[tonumber(r.c,16)]=true end end
    if o and matches(o,target) and visible(o,required) then return true,'matched' end
    Wait(150)
    if not alive() then return end
    local result,method=transact(p,target,alive,required,false)
    return result~=nil,method
end
function A.clear()
    serial=serial+1
    editor,A.staged,A.entryComponents=nil,nil,nil
end
local function outputs(o)
    local t=numeric(o)
    return A.hair(t),A.styles(t)
end
function A.begin(p,preset,data,o)
    if not o then A.clear() return end
    local defaults={v=2,items={},model=o.model,refs=o.refs}
    local used={}
    for _,id in pairs(data.wear or {}) do used[id]=true end
    for _,r in ipairs(o.items) do if not used[r.h] then defaults.items[#defaults.items+1]=r end end
    editor={ped=p,defaults=defaults,initial=o,last=o,evidence=A.stageComponents(o)}
    return outputs(o)
end
function A.edit(p,preset,data)
    local s=editor
    if not s or p~=s.ped or s.last.model~=preset.model then return end
    local alive=job(p,preset.model,function()return editor==s end)
    local target,why,wear
    if data.reset then target=A.validate(s.initial,preset.model,data.wear,data.styles) end
    if not target then target,why,wear=build(p,preset,data,s.defaults,s.last,alive,true) end
    local o
    if target and alive() then
        o,why=apply(p,s.last,target,alive,s.evidence)
    end
    if not o then
        local back=alive() and frame(p,preset.model)
        local safe=back and matches(back,s.last) and visible(back,s.evidence)
        if not safe and alive() then
            local issue=A.issue
            safe=transact(p,s.last,alive,s.evidence,true)
            A.issue=issue
        end
        if not safe and editor==s then editor=nil end
        return false,why or (safe and 'That combination was declined. Previous look restored.' or 'Choose the model again to reset the preview.'),not not safe
    end
    if wear then
        for k in pairs(data.wear) do data.wear[k]=nil end
        for k,h in pairs(wear) do data.wear[k]=h end
    end
    s.last,s.evidence=o,A.stageComponents(o)
    s.changed=GetGameTimer()
    -- Delayed masking samples are cancelled by any subsequent edit or save.
    if CreateThread then
        CreateThread(function()
            for _,delay in ipairs({750,1750}) do
                Wait(delay)
                if not alive() then return end
                local now=frame(p,preset.model)
                if not alive() then return end
                if not now or not matches(now,o) or not visible(now,s.evidence) then
                    if not alive() then return end
                    A.report('editor',preset,data)
                    if not transact(p,o,alive,s.evidence,true) and alive() then
                        A.report('editor',preset,data,'restore')
                    end
                    return
                end
            end
            local shirt=map(o)['1B3E549C']
            if alive() and shirt and shirt.h=='F767B83D' and TriggerServerEvent then
                TriggerServerEvent('bm_appearance:wearSample',shirt.v,#o.items,o.refs~=nil)
            end
        end)
    end
    return true,nil,nil,nil,outputs(o)
end
function A.forSave(p,m,data)
    if not m then return end
    local s=editor
    if s and (s.ped~=p or s.last.model~=m) then return end
    local alive=job(p,m,function()return s==editor end)
    if s and s.changed and GetPlayerOutfitComponents then
        local remaining=s.changed+750-GetGameTimer()
        if remaining>0 then Wait(remaining) end
    end
    local o=settle(p,m,alive,1800,s and s.last,s and s.evidence)
    if not o and s and alive() then
        o=transact(p,s.last,alive,s.evidence,true)
    end
    if o and alive() and A.hasSkin(o) and A.validate(o,m,data.wear,data.styles) then
        local seen=meshes(o) or {}
        for _,r in ipairs(o.items) do r.rendered=seen[tonumber(r.c,16)] or nil end
        o.refs=s and s.last.refs or cached(o)
        remember(o)
        return o
    end
end

-- Inventory requests are atomic at the visual boundary. Preserve model parts and
-- unrelated garments, and restore the original set if a partial application fails.
function A.equip(p,model,changes,valid,equal)
    local m=('0x%016X'):format(model)
    local alive=job(p,m,valid)
    local source=settle(p,m,alive,1600)
    if not source then return false,'incomplete_body' end
    local prior=numeric(source)
    local ordered={}
    for slot,x in pairs(changes) do
        if x.remove and prior[slot] and not equal(prior[slot],x) then return false,'stale_piece' end
        ordered[x.index]=slot
    end
    local plan={v=2,model=m,items={}}
    for _,x in ipairs(source.items) do
        if not changes[tonumber(x.c,16)] then table.insert(plan.items,x) end
    end
    for _,slot in ipairs(ordered) do
        local x=changes[slot]
        if not x.remove then table.insert(plan.items,row(hex(slot),hex(x.hash),hex(x.variant))) end
    end
    if not A.validate(plan,m) then return false,'invalid_set' end
    local evidence=A.stageComponents(source)
    local ok=transact(p,plan,alive,evidence,false)
    if not alive() then return false,'character_changed' end
    if ok then return true end
    local restored=transact(p,source,alive,evidence,true)
    return false,restored and 'unverified' or 'rollback_failed'
end
