local S,C=BMStores,BMConfig.retail
local function key(row) return ('bm_test_v1_%s_%s_%s'):format(C.cashProvider,row.account_id,row.citizen_id) end
function S.forget(row)
    for _,provider in ipairs({'test','shadow',''}) do
        DeleteResourceKvp(('bm_test_v1_%s_%s_%s'):format(provider,row.account_id,row.citizen_id))
    end
end
function S.read(row)
    local raw=GetResourceKvpString(key(row))
    if raw and raw~='' then return json.decode(raw) end
    return {balance=C.testCash,owned={},history={},sets={}}
end
local function save(row,state)
    local raw=json.encode(state)
    SetResourceKvp(key(row),raw)
    assert(GetResourceKvpString(key(row))==raw,'Retail storage unavailable')
end
S.saveWardrobe=save
function S.archive(row)
    if not row then return end
    local state=S.read(row)
    if state.history[1] and state.history[1].revision==row.revision then return end
    table.insert(state.history,1,{revision=row.revision,id=row.preset,wear=row.wear,body=row.body,hair=row.hair,styles=row.styles,time=os.time()})
    while #state.history>math.max(1,C.historyLimit) do table.remove(state.history) end
    save(row,state)
end
function S.options(src)
    local uniforms={}
    for _,u in ipairs(C.uniforms) do
        if not u.ace or IsPlayerAceAllowed(src,u.ace) then uniforms[#uniforms+1]=u end
    end
    return uniforms
end
function S.allowed(src,wear,previous,items,bagItem)
    local ok={}
    for _,u in ipairs(S.options(src)) do
        for _,id in ipairs(u.parts) do ok[id]=true end
        if u.ace=='bm.uniform.police' then ok['2EE324B7']=true;ok['A3982608']=true end
    end
    for slot,id in pairs(wear) do
        if items[id] and items[id].uniform and not ok[id] and (previous or {})[slot]~=id
            and not (bagItem and id==bagItem and BMConfig.travelUniform(items[id])) then return false end
    end
    return S.compatible(wear)
end
function S.near(src)
    if GetPlayerRoutingBucket(src)~=0 then return end
    local ped=GetPlayerPed(src)
    if not ped or ped==0 then return end
    return S.nearest(GetEntityCoords(ped))
end
function S.valid(src,grant)
    if grant.wardrobe then return true end
    local s,r=S.near(src)
    return s and s.id==grant.site and r==grant.point
end
-- Experimental men's short-sleeve families. Client confirms the native state on the worn item.
-- State references: https://github.com/HelloMoon-1/save-garage/blob/main/engine/wearstates.py
local trialShirts={['Cuban Shirt']=true,['Hawaiian Shirt']=true,['Japan Graphic Shirt']=true,
    ['Ferruccio Tucci Cuban Shirt']=true,['Rib Knit Buttoned Shirt']=true}
function S.shopStyles(offer,previous,submitted,wear)
    local id=wear.Shirts
    if not id or not offer.shirtStyles or not offer.shirtStyles[id] then return previous end
    local key='s1B3E549C'..id
    local v=submitted and submitted[key]
    if v~='44E21C90' and v~='00000000' and v~='D0E9DCBF' and v~='F656C40F' then return previous end
    local result={}
    for k,value in pairs(previous or {}) do
        if k:sub(1,9)~='s1B3E549C' then result[k]=value end
    end
    result[key]=v
    return result
end
function S.offer(src,row,items,wardrobe)
    local state=S.read(row)
    if C.cashProvider=='shadow' and not state.seeded then
        local ok,initial=pcall(function()
            local wallet=exports[C.wallet.resource]
            local player=wallet:GetPlayer(src)
            local character=wallet:GetCharacter(src)
            if not player or not character or player.citizen_id~=row.citizen_id or
                character.citizen_id~=row.citizen_id or character.slot~=row.slot then return end
            return math.tointeger(player[C.wallet.account])
        end)
        if not ok or not initial or initial<0 then return nil,nil,nil,'Wallet unavailable or identity mismatch.' end
        state.balance=initial
        state.seeded=true
        save(row,state)
    end
    local s,r
    if not wardrobe then s,r=S.near(src);if not s then return end end
    local room=wardrobe or C.rooms[s.id]==r
    local offer={title=wardrobe and 'Personal wardrobe' or s.name,room=room,ink=not room and s.stock=='ink',salon=not room and s.stock=='salon',
        prices={},shirtStyles={},owned=state.owned,balance=state.balance,sets=state.sets}
    if not room then
        for _,id in ipairs(C.stockOverrides[s.id] or S.data.stock[s.stock] or {}) do
            local item=items[id]
            if item and not item.uniform and
                (item.group=='Tattoos')==offer.ink then
                offer.prices[id]=S.price(id)
                if item.group=='Shirts' and item.sex==1 and trialShirts[item.label:match('^(.-) · ')] then
                    offer.shirtStyles[id]=true
                end
            end
        end
    end
    return offer,s,r
end
function S.buy(src,row,grant,ids,items,model,rules)
    if (C.cashProvider~='test' and C.cashProvider~='shadow') or not model or grant.offer.room or not S.valid(src,grant) then return end
    if type(ids)=='string' then ids={ids} end
    if type(ids)~='table' or #ids<1 or #ids>128 then return end
    local state=S.read(row)
    if C.cashProvider=='shadow' and not state.seeded then return end
    -- Validate the whole basket against this branch before changing the saved balance.
    local seen,total={},0
    for n=1,#ids do
        local id=ids[n]
        if type(id)~='string' or seen[id] then return end
        local price,i=grant.offer.prices[id],items[id]
        if not i or not price or price~=S.price(id) or rules.disabled[id] or rules.disabled[i.group] or
            (i.sex~=0 and i.sex~=(model.group=='Men' and 1 or 2)) then return end
        seen[id]=true
        if not state.owned[id] then total=total+price end
    end
    if state.balance<total then return {ok=false,error='Insufficient test cash'} end
    if total>0 then
        state.balance=state.balance-total
        for id in pairs(seen) do state.owned[id]=true end
        save(row,state)
    end
    return {ok=true,balance=state.balance,charged=total}
end
function S.set(src,row,name,remove)
    if type(name)~='string' or #name>36 or not name:find('%S') or name:find('%c') then return end
    local state=S.read(row)
    local list=state.sets
    for i,v in ipairs(list) do if v.name==name then table.remove(list,i);break end end
    if not remove then
        if #list>=12 then return {ok=false,error='Remove a saved outfit first'} end
        list[#list+1]={name=name,id=row.preset,wear=row.wear,styles=row.styles}
    end
    save(row,state)
    return {ok=true,sets=list}
end

-- One saved counter per branch. Preserve previously surveyed rooms only.
local mapKey='bm_test_desks_v2'
local custom=json.decode(GetResourceKvpString(mapKey) or '{}')
local original=C.desks
local old=json.decode(GetResourceKvpString('bm_test_racks_v1') or '{}')
for id,list in pairs(old) do
    for _,p in ipairs(list) do if p.kind=='room' and not C.rooms[id] then C.rooms[id]=p end end
end
local function sync(src)
    C.desks={}
    for id,p in pairs(original) do C.desks[id]=p end
    for id,p in pairs(custom) do C.desks[id]=p end
    if src then TriggerClientEvent('bm_appearance:desks',src,C.desks,C.rooms) end
end
sync()
RegisterNetEvent('bm_appearance:getDesks',function() sync(source) end)
if not BMConfig.debug then return end
local function authorised(src)
    return src and src>0 and IsPlayerAceAllowed(src,'command.bmdesk') and GetPlayerRoutingBucket(src)==0
end
local function store(id,point)
    local prev=custom[id]
    custom[id]=point
    local raw=json.encode(custom)
    SetResourceKvp(mapKey,raw)
    if GetResourceKvpString(mapKey)~=raw then custom[id]=prev;return false end
    sync(-1)
    return true
end
local function distance(p,s)
    return (s.x-p.x)^2+(s.y-p.y)^2+(s.z-p.z)^2
end
RegisterCommand('bmdesk',function(src,args)
    src=tonumber(src)
    if not authorised(src) then return end
    local function hint(msg) TriggerClientEvent('bm_appearance:pedHint',src,msg) end
    local pos=GetEntityCoords(GetPlayerPed(src))
    if not pos then return end
    local branch,best=nil,40^2
    local wanted=args[1]
    if wanted=='reset' then wanted=args[2] end
    for _,s in ipairs(S.sites) do
        local d=distance(pos,s)
        if (not wanted or wanted==s.id) and d<best and math.abs(s.z-pos.z)<6 then best,branch=d,s end
    end
    if not branch then return hint('No matching store within 40 m.') end
    local point
    if args[1]~='reset' then point={x=pos.x,y=pos.y,z=pos.z} end
    if not store(branch.id,point) then return hint('Could not verify counter save.') end
    hint(branch.name..' / '..branch.id..(point and ' · Counter saved' or ' · Counter reset'))
end,true)
RegisterCommand('bmsurvey',function(src)
    src=tonumber(src)
    if authorised(src) then TriggerClientEvent('bm_appearance:surveyStart',src,C.desks) end
end,false)
RegisterNetEvent('bm_appearance:surveyAction',function(token,action,index,position)
    local src=tonumber(source)
    if not src or type(token)~='number' then return end
    local function send(err,target,saved)
        TriggerClientEvent('bm_appearance:surveyAnswer',src,token,err or '',target or 0,saved or false)
    end
    if not authorised(src) then return send('Requires command.bmdesk and the main world.') end
    local site=type(index)=='number' and S.sites[math.tointeger(index)]
    if not site then return send('Unknown shop.') end
    if action=='go' then return send(nil,index) end
    if action~='save' and action~='advance' then return send('Unknown action.') end
    local ped=GetPlayerPed(src)
    local pos=ped and ped~=0 and GetEntityCoords(ped)
    if not pos or not (distance(pos,site)<40^2 and math.abs(pos.z-site.z)<6) then
        return send('Move closer to the selected shop before saving.')
    end
    if type(position)~='table' or type(position.x)~='number' or type(position.y)~='number' or
        type(position.z)~='number' or not (distance(pos,position)<0.75^2) then
        return send('Position still syncing. Stand still and retry.')
    end
    if not store(site.id,{x=pos.x,y=pos.y,z=pos.z}) then return send('Save failed. Stayed at this shop.') end
    send(nil,action=='advance' and S.sites[index+1] and index+1 or 0,true)
end)
