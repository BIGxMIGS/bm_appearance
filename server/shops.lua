-- Shop balances are separate from RP money. Resource keys remain compatible.
local shop,config=BMStores,BMConfig.retail
local function storage(character,provider)
    return table.concat({'bm_test_v1',provider or config.cashProvider,character.account_id,character.citizen_id},'_')
end
function shop.forget(character)
    for _,provider in ipairs({'','shadow','test'}) do DeleteResourceKvp(storage(character,provider)) end
end
function shop.read(character)
    local encoded=GetResourceKvpString(storage(character))
    if not encoded or encoded=='' then return {sets={},owned={},history={},balance=config.testCash} end
    local record=json.decode(encoded)
    assert(type(record)=='table' and type(record.balance)=='number' and type(record.owned)=='table','Invalid shop record')
    record.history,record.sets=record.history or {},record.sets or {}
    return record
end
function shop.saveWardrobe(character,state)
    local k,encoded=storage(character),json.encode(state)
    SetResourceKvp(k,encoded)
    assert(GetResourceKvpString(k)==encoded,'Shop save unconfirmed')
end
function shop.archive(character)
    if not character then return end
    local record=shop.read(character)
    local history=record.history
    if history[1] and history[1].revision==character.revision then return end
    local entry={id=character.preset,time=os.time()}
    for _,k in ipairs({'wear','body','hair','styles','revision'}) do entry[k]=character[k] end
    table.insert(history,1,entry)
    for i=#history,math.max(config.historyLimit,1)+1,-1 do history[i]=nil end
    shop.saveWardrobe(character,record)
end
function shop.options(src)
    local available={}
    for _,set in ipairs(config.uniforms) do
        if not set.ace or IsPlayerAceAllowed(src,set.ace) then table.insert(available,set) end
    end
    return available
end
function shop.allowed(src,wear,previous,catalogue,bag)
    if not shop.compatible(wear) then return false end
    local permits={}
    for _,set in ipairs(shop.options(src)) do
        for _,id in ipairs(set.parts) do permits[id]=true end
        if set.ace=='bm.uniform.police' then permits['2EE324B7'],permits.A3982608=true,true end
    end
    for k,id in pairs(wear) do
        local item=catalogue[id]
        if item and item.uniform and not permits[id] and (previous or {})[k]~=id then
            if not (id==bag and BMConfig.travelUniform and BMConfig.travelUniform(item)) then return false end
        end
    end
    return true
end
function shop.near(src)
    local actor=GetPlayerPed(src)
    if actor and actor~=0 and GetPlayerRoutingBucket(src)==0 then return shop.nearest(GetEntityCoords(actor)) end
end
function shop.valid(src,grant)
    if grant.wardrobe then return true end
    local branch,point=shop.near(src)
    return branch~=nil and branch.id==grant.site and point==grant.point
end
-- Wear state families documented in HelloMoon-1/save-garage, engine/wearstates.py.
local sleeves={['Cuban Shirt']=true,['Japan Graphic Shirt']=true,['Hawaiian Shirt']=true,
    ['Rib Knit Buttoned Shirt']=true,['Ferruccio Tucci Cuban Shirt']=true}
local acceptable={['44E21C90']=true,['00000000']=true,D0E9DCBF=true,F656C40F=true}
function shop.shopStyles(offer,previous,submitted,wear)
    local shirt=wear.Shirts
    if not shirt or not (offer.shirtStyles or {})[shirt] then return previous end
    local prefix='s1B3E549C'
    local value=(submitted or {})[prefix..shirt]
    if not acceptable[value] then return previous end
    local styles={[prefix..shirt]=value}
    for key,v in pairs(previous or {}) do if key:sub(1,#prefix)~=prefix then styles[key]=v end end
    return styles
end
local function openingBalance(src,character)
    local service=exports[config.wallet.resource]
    local user,selected=service:GetPlayer(src),service:GetCharacter(src)
    if user and selected and selected.slot==character.slot and user.citizen_id==character.citizen_id
        and selected.citizen_id==character.citizen_id then return math.tointeger(user[config.wallet.account]) end
end
function shop.offer(src,character,catalogue,personal)
    local site,point
    if not personal then
        site,point=shop.near(src)
        if not site then return end
    end
    local state=shop.read(character)
    if config.cashProvider=='shadow' and not state.seeded then
        local ok,total=pcall(openingBalance,src,character)
        if not ok or not total or total<0 then return nil,nil,nil,'Wallet unavailable or identity mismatch.' end
        state.seeded,state.balance=true,total
        shop.saveWardrobe(character,state)
    end
    local room=personal or point==config.rooms[site.id]
    local offer={room=room,title=personal and 'Personal wardrobe' or site.name,
        sets=state.sets,owned=state.owned,balance=state.balance,prices={},shirtStyles={},
        salon=not room and site.stock=='salon',ink=not room and site.stock=='ink'}
    if room then
        for id,item in pairs(catalogue) do
            if item.group=='Shirts' and item.sex==1 and sleeves[item.label:match('^(.-) · ')] then offer.shirtStyles[id]=true end
        end
        return offer,site,point
    end
    local goods=config.stockOverrides[site.id] or shop.data.stock[site.stock] or {}
    for _,id in ipairs(goods) do
        local item=catalogue[id]
        if item and not item.uniform and (item.group=='Tattoos')==offer.ink then
            offer.prices[id]=shop.price(id)
            if item.group=='Shirts' and item.sex==1 and sleeves[item.label:match('^(.-) · ')] then offer.shirtStyles[id]=true end
        end
    end
    return offer,site,point
end
function shop.buy(src,character,grant,cart,catalogue,model,rules)
    if not model or grant.offer.room or not shop.valid(src,grant) then return end
    if config.cashProvider~='shadow' and config.cashProvider~='test' then return end
    if type(cart)=='string' then cart={cart} end
    if type(cart)~='table' or #cart<1 or #cart>128 then return end
    local record=shop.read(character)
    if config.cashProvider=='shadow' and not record.seeded then return end
    local sex=model.group=='Men' and 1 or 2
    local subtotal,basket=0,{}
    for i=1,#cart do
        local id=cart[i]
        if type(id)~='string' or basket[id] then return end
        local item,price=catalogue[id],grant.offer.prices[id]
        if not item or item.uniform or rules.disabled[item.group] or rules.disabled[id] or
            (item.sex~=0 and item.sex~=sex) or not price or price~=shop.price(id) then return end
        basket[id]=true
        if not record.owned[id] then subtotal=subtotal+price end
    end
    if subtotal>record.balance then return {ok=false,error='Insufficient test cash'} end
    if subtotal>0 then
        for id in pairs(basket) do record.owned[id]=true end
        record.balance=record.balance-subtotal
        shop.saveWardrobe(character,record)
    end
    return {ok=true,charged=subtotal,balance=record.balance}
end
function shop.set(src,character,name,remove)
    if type(name)~='string' or #name>36 or name:find('%c') or not name:find('%S') then return end
    local record=shop.read(character)
    local nextSets={}
    for _,entry in ipairs(record.sets) do if entry.name~=name then table.insert(nextSets,entry) end end
    if not remove then
        if #nextSets>=12 then return {ok=false,error='Remove a saved outfit first'} end
        table.insert(nextSets,{id=character.preset,wear=character.wear,styles=character.styles,name=name})
    end
    record.sets=nextSets
    shop.saveWardrobe(character,record)
    return {ok=true,sets=nextSets}
end
local function load(key) return json.decode(GetResourceKvpString(key) or '{}') end
for id,points in pairs(load('bm_test_racks_v1')) do
    for _,point in ipairs(points) do
        if point.kind=='room' then config.rooms[id]=config.rooms[id] or point end
    end
end
local desks={}
for id,point in pairs(config.desks) do desks[id]=point end
for id,point in pairs(load('bm_test_desks_v2')) do desks[id]=point end
config.desks=desks
RegisterNetEvent('bm_appearance:getDesks',function()
    TriggerClientEvent('bm_appearance:desks',source,desks,config.rooms)
end)
