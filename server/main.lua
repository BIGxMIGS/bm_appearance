local items, groups = {}, {}
for _, item in ipairs(BMConfig.loadWardrobe()) do
    items[item.id] = item
    groups[item.group] = true
end
for id,item in pairs(BMConfig.npcPieces or {}) do items[id]=item end
local key = 'creator_rules_v1'
local rules = json.decode(GetResourceKvpString(key) or '{"disabled":{},"defaults":{},"editing":true}')
-- Legacy saves stored several layers under a single wardrobe key.
local oldSlot={Shirts='top',Sweatshirts='top',Hoodies='top',Jackets='top',Vests='top',
    Shorts='bottom',Skirts='bottom',Leggings='bottom',Helmets='Hats'}
-- Reconcile old multi-selection saves consistently, independent of Lua table order.
local rank={bottom=1,Shorts=2,Skirts=3,top=1,Shirts=2,Sweatshirts=1,Hoodies=2,Vests=3,outer=4}
local function outfit(preset, choices, reading, previous, travelId)
    if type(choices) ~= 'table' then return nil end
    local result, count, selected = {}, 0, {}
    local sex = preset.group == 'Men' and 1 or 2
    for keyName, id in pairs(choices) do
        local slot=keyName
        if reading and id~="off" and not items[id] then
            id=nil
        elseif reading and BMConfig.lockedUnderwear(slot) and id=='off' then
            id=nil -- ignore a removal saved under the previous config
        elseif BMConfig.removalSlot(slot) then
            if id ~= 'off' then return nil end
        else
            local item = items[id]
            if item and item.sourceModel and not reading and id~=travelId and (previous or {})[slot]~=id then return nil end
            if item and item.group=='Tattoos' and slot=='Tattoos' then slot=item.slot end
            if reading and slot=='Bras' and item and item.sex==1 and item.slot=='top' then
                -- A few men's long sleeves used the old bra key. Prefer an explicit top.
                if choices.top and items[choices.top] and items[choices.top].slot=='top' then goto continue end
                slot='top'
            end
            if item and (oldSlot[item.group]==slot or (slot=='top' and item.slot=='Tank')) then slot=item.slot end
            if result[slot] or not item or item.slot ~= slot or rules.disabled[item.group] or rules.disabled[id]
                or (item.sex ~= 0 and item.sex ~= sex) then return nil end
            local layer=BMConfig.clothingLayer(item)
            if layer then
                local prior=selected[layer]
                if prior then
                    if not reading then return nil end
                    if rank[slot]>rank[prior] then result[prior]=nil else slot=prior id=result[prior] end
                end
                selected[layer]=slot
            end
            -- Hair, jewellery and ink share the same overall outfit budget.
            count=count+1
            if count>64 then return nil end
        end
        result[slot] = id
        ::continue::
    end
    if result.Dresses then
        local special=items[result.Dresses]
        for k,id in pairs(result) do
            if k~='Dresses' and items[id] and BMConfig.layersConflict(special,items[id]) then return nil end
        end
    end
    if previous and not BMConfig.underwearRemovable then
        for _,keyName in ipairs({'Bras','Briefs'}) do
            if previous[keyName] and not result[keyName] then return nil end
        end
    end
    return result
end

-- Native styles are eight hex digits keyed by exact category and item hash.
local function stylesOf(value)
    if type(value)~='table' then return nil end
    local result,count={},0
    for k,v in pairs(value) do
        if type(k)~='string' or #k~=17 or not k:match('^s%x+$') or type(v)~='string' or #v~=8 or not v:match('^%x+$') then return nil end
        count=count+1
        if count>64 then return nil end
        result[k]=v:upper()
    end
    return count>0 and result or nil
end

-- Keep up to five named outfits inside the owning character's appearance.
local function looksOf(looks, reading)
    if type(looks) ~= 'table' then return nil end
    local output, count = {}, 0
    for index,look in pairs(looks) do
        count = count + 1
        if type(index)~='number' or index%1~=0 or index<1 or index>5 or count>5 then return nil end
        local name = type(look)=='table' and look.name
        local p = type(name)=='string' and BMConfig.find(BMConfig.presets,look.id)
        local pieces = p and not rules.disabled[p.id] and outfit(p,look.wear,reading)
        if pieces and #name<=96 and utf8.len(name) and utf8.len(name)<=24 and name:find('%S') and not name:find('%c') then
            output[#output+1]={id=p.id,name=name,wear=pieces,styles=stylesOf(look.styles)}
        elseif not reading then return nil end
    end
    table.sort(output,function(a,b) return a.name<b.name end)
    return output
end

local function available(id)
    local preset=not rules.disabled[id] and BMConfig.find(BMConfig.presets,id)
    if preset and preset.starterBody and rules.disabled[preset.portrait] then return nil end
    return preset
end

-- Private tables in VI:MP's own SQLite file. No framework or economy tables.
-- A configured adapter is the only store. Never create fallback accounts when it fails.
local adapter=BMConfig.characterAdapter
local inventory=BMConfig.clothingAfterEntry=='inventory'
local cosmetic=BMConfig.cosmeticChoices
local function cosmeticStyles(styles,wear,hair)
    local keep,out={},{}
    for _,hash in pairs(wear or {}) do keep[hash]=true end
    for _,value in pairs(hair or {}) do keep[value:sub(1,8)]=true end
    for k,v in pairs(styles or {}) do
        if keep[k:sub(10,17):upper()] then out[k]=v end
    end
    return next(out) and out or nil
end

local function fetchRows(owner)
    local result=exports[adapter]:CreatorList(owner)
    if type(result)~='table' or result.ok~=true or type(result.rows)~='table' then
        error('Character adapter unavailable.')
    end
    local ids,slots,account={},{}
    local function positive(n) return type(n)=='number' and math.tointeger(n) and n>0 end
    local count=0
    for index,row in pairs(result.rows) do
        count=count+1
        if not positive(index) or index>32 or type(row)~='table' or
            not positive(row.account_id) or (account and account~=row.account_id) or
            not positive(row.citizen_id) or ids[row.citizen_id] or not positive(row.revision) or
            not positive(row.slot) or row.slot>32 or slots[row.slot] or
            (row.last_slot~=nil and (not positive(row.last_slot) or row.last_slot>32)) or
            type(row.first_name)~='string' or type(row.last_name)~='string' or
            (row.archived~=0 and row.archived~=1 and type(row.archived)~='boolean') or
            type(row.appearance)~='table' then error('Invalid CreatorList row.') end
        ids[row.citizen_id],slots[row.slot],account=true,true,row.account_id
        row.archived=(row.archived==true or row.archived==1) and 1 or 0
        row.appearance=json.encode(row.appearance)
    end
    for i=1,count do if not result.rows[i] then error('Sparse CreatorList.') end end
    return result.rows
end

local function commit(operation,owner,slot,row,encoded,data)
    local change={operation=operation,owner=owner,slot=slot}
    if row then
        change.account_id,change.citizen_id,change.revision=row.account_id,row.citizen_id,row.revision
    end
    if encoded then change.appearance=json.decode(encoded) end
    if operation=='create' then change.first_name,change.last_name=data.first_name,data.last_name end
    local ack=exports[adapter]:CreatorSave(change)
    if type(ack)~='table' or ack.ok~=true then return nil end
    if operation=='update' and ack.revision~=row.revision+1 then return nil end
    return ack
end

local query=VimpDbQuery
if not adapter then
query([[CREATE TABLE IF NOT EXISTS creator_accounts(
 id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL UNIQUE, last_slot INTEGER)]])
query([[CREATE TABLE IF NOT EXISTS creator_characters(
 id INTEGER PRIMARY KEY AUTOINCREMENT, account INTEGER NOT NULL REFERENCES creator_accounts(id),
 slot INTEGER NOT NULL CHECK(slot BETWEEN 1 AND 32), first_name TEXT NOT NULL, last_name TEXT NOT NULL,
 appearance TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1, archived INTEGER NOT NULL DEFAULT 0,
 UNIQUE(account,slot))]])
end
local sessions,serial={},0
local function join(id)
    local src=tonumber(id)
    if not src or sessions[src] then return end
    local bucket=GetPlayerRoutingBucket(src) or 0
    if bucket==BMConfig.bucketBase+src then bucket=0 end
    sessions[src]={src=src,bucket=bucket}
    SetPlayerRoutingBucket(src,BMConfig.bucketBase+src)
end
AddEventHandler('playerJoining',function() join(source) end)

AddEventHandler('onResourceStop',function(res)
    if res~=GetCurrentResourceName() then return end
    for src,p in pairs(sessions) do
        if GetPlayerRoutingBucket(src)==BMConfig.bucketBase+src then SetPlayerRoutingBucket(src,p.bucket) end
    end
end)
for _,id in ipairs(GetPlayers()) do join(id) end
local function fail(msg) return {ok=false,error=msg} end
local function valid(s,n)
    return type(s)=='string' and #s<=4*n and utf8.len(s) and utf8.len(s)<=n and not s:find('%c')
end
-- VI-MP #184, 023c48b. Never accept sparse arrays, foreign fields or out-of-range values.
local function validBody(body)
    if type(body)~='table' then return end
    local count=0
    for index,value in pairs(body) do
        if type(index)~='number' or index%1~=0 or index<1 or index>37
            or type(value)~='number' or value%1~=0 then return end
        if index==37 then
            if value<95 or value>125 then return end
        elseif value< -100 or value>100 then return end
        count=count+1
    end
    if count==37 then return body end
end

-- Only selected characters are shared. No client can publish a preview.
local function shareBody(p)
    local body=p.active.appearance.body
    p.sharedBucket=GetPlayerRoutingBucket(p.src)
    for id,other in pairs(sessions) do
        if other~=p and other.active and GetPlayerRoutingBucket(id)==p.sharedBucket then
            if body then TriggerClientEvent('bm_appearance:body',id,p.src,body) end
            local theirs=other.active.appearance.body
            if theirs then TriggerClientEvent('bm_appearance:body',p.src,id,theirs) end
        end
    end
end
local function clearBody(src)
    TriggerClientEvent('bm_appearance:body',-1,src,false)
end

-- Refresh both directions on a routing change. Only send saved bodies,
-- never pending edits, and tell former peers to release the old copy.
local function refreshBuckets()
    for src,p in pairs(sessions) do
        if p.active and p.sharedBucket~=GetPlayerRoutingBucket(src) then
            for id,peer in pairs(sessions) do
                if peer~=p and peer.active and peer.sharedBucket==p.sharedBucket then
                    TriggerClientEvent('bm_appearance:body',id,src,false)
                    TriggerClientEvent('bm_appearance:body',src,id,false)
                end
            end
            shareBody(p)
            if BMConfig.refreshInventoryOnBucket and p.ticket then
                TriggerClientEvent('bm_appearance:inventoryRefresh',src,p.ticket,p.active.citizen_id,'bucket')
            end
        end
    end
end
CreateThread(function()
    while true do
        Wait(1500)
        refreshBuckets()
    end
end)

-- Never record selector/preview coordinates or accept positions in NUI requests.
local function positionKey(citizen)
    return 'last_position:'..tostring(adapter or 'local')..':'..tostring(citizen)
end
local function validPosition(v)
    return v and type(v.x)=='number' and type(v.y)=='number' and type(v.z)=='number'
        and math.abs(v.x)<20000 and math.abs(v.y)<20000 and math.abs(v.z)<3000
        and not (v.x==0 and v.y==0 and v.z==0)
end
local function lastPosition(citizen)
    local raw=GetResourceKvpString(positionKey(citizen))
    if not raw or raw=='' then return end
    local ok,v=pcall(json.decode,raw)
    if ok and type(v)=='table' and validPosition(v) then
        return {id='__last',x=v.x,y=v.y,z=v.z,heading=tonumber(v.heading) or 0.0,exact=true}
    end
end
local trackPosition=(BMConfig.spawnSelector and BMConfig.lastLocation) or
    (not BMConfig.spawnSelector and BMConfig.spawnMode=='last')
local function rememberPosition(p)
    if not trackPosition or not p or not p.active or p.menu then return end
    if GetPlayerRoutingBucket(p.src)~=0 then return end
    local ped=GetPlayerPed(p.src)
    if not ped or ped==0 then return end
    local v=GetEntityCoords(ped)
    if not validPosition(v) then return end
    local point={x=v.x,y=v.y,z=v.z,heading=GetEntityHeading and GetEntityHeading(ped) or 0.0,exact=true}
    SetResourceKvp(positionKey(p.active.citizen_id),json.encode(point))
end
if trackPosition then
    AddEventHandler('onResourceStop',function(res)
        if res==GetCurrentResourceName() then
            for _,p in pairs(sessions) do pcall(rememberPosition,p) end
        end
    end)
    CreateThread(function()
        while true do
            Wait(5000)
            for _,p in pairs(sessions) do pcall(rememberPosition,p) end
        end
    end)
end
AddEventHandler('playerDropped',function()
    local src=tonumber(source)
    pcall(rememberPosition,sessions[src])
    if sessions[src] and sessions[src].active then clearBody(src) end
    sessions[src]=nil
end)

-- Keep preset hair separate from wardrobe selections. The client also checks
-- the native category before using either model-specific hash/variant pair.
local function hairOf(value)
    if type(value)~='table' then return nil end
    local hair={}
    for _,name in ipairs({'Hair','Hair colour'}) do
        local s=value[name]
        if type(s)=='string' and #s==16 and s:match('^%x+$') and s:sub(1,8)~='00000000' then
            hair[name]=s:upper()
        end
    end
    return next(hair) and hair or nil
end
local function list(owner)
    local rows=adapter and fetchRows(owner) or query([[SELECT a.id AS account_id,a.last_slot,c.id+99 AS citizen_id,c.slot,c.first_name,c.last_name,
        c.appearance,c.revision,c.archived FROM creator_accounts a JOIN creator_characters c ON c.account=a.id
        WHERE a.owner=? ORDER BY c.slot]],{owner})
    for i=#rows,1,-1 do
        if rows[i].slot>BMConfig.maxCharacters then table.remove(rows,i) end
    end
    local bySlot,rawProfiles={},{}
    for _,row in ipairs(rows) do
        rawProfiles[row.slot]=row.appearance
        row.archived=tonumber(row.archived)==1
        local profile=json.decode(row.appearance)
        local model=available(profile.bm_ped or profile.jdm_ped)
        row.body=validBody(profile.body)
        row.hair=hairOf(profile.hair)
        row.styles=stylesOf(profile.styles)
        row.travelWear=profile.travelWear
        local legacyTank=row.travelWear and items[row.travelWear.top]
        if legacyTank and legacyTank.slot=='Tank' then
            row.travelWear.Tank,row.travelWear.top=legacyTank.id,nil
        end
        row.preset=model and model.id
        local choices=profile.wear or {}
        if inventory then
            choices=cosmetic(profile.cosmetics or choices)
            row.styles=cosmeticStyles(row.styles,choices,row.hair)
        end
        row.wear=model and outfit(model,choices,true) or {}
        row.outfit=BMOutfit and BMOutfit.load(profile,model,row) or nil
        row.looks=not inventory and looksOf(profile.looks or {},true) or {}
        row.created=profile.created
        if BMConfig.showDescription and profile.description~='Enable showDescription in config file' then
            row.description=profile.description
        end
        row.appearance=nil
        bySlot[row.slot]=row
    end
    return rows,bySlot,rawProfiles
end
-- A restricted command grants one edit of the currently selected character.
-- Retain the issuer session too so a reused player ID cannot inherit permission.
local function authorised(issuer,target)
    return issuer==0 or (issuer and sessions[issuer.src]==issuer and
        ((not BMConfig.pedMenuRequireAce and issuer.src==target) or IsPlayerAceAllowed(issuer.src,'command.pedmenu')))
end
local function openPedMenu(sourceId,args)
    local src=tonumber(sourceId)
    local issuer=src==0 and 0 or sessions[src]
    local function hint(message)
        if src==0 then print(message) else TriggerClientEvent('bm_appearance:pedHint',src,message) end
    end
    local id=src
    if args[1] then
        if args[2] or not tostring(args[1]):match('^%d+$') then return hint('Use /pedmenu [player ID].') end
        id=tonumber(args[1])
    end
    if not authorised(issuer,id) then return hint("Permission denied.") end
    local p=sessions[id]
    if not p or not p.active or not p.ticket or not p.owner then return hint('Choose an online player with an active character.') end
    if not rules.editing then return hint('Character editing is disabled.') end
    local _,slots=list(p.owner)
    local row=slots[p.active.slot]
    if not row or row.archived or row.citizen_id~=p.active.citizen_id or not row.preset then return hint('Character unavailable.') end
    if p.menu and (p.menu.offer or authorised(p.menu.issuer,id)) and os.time()<p.menu.expires then return hint('This player already has the editor open.') end
    serial=serial+1
    p.outfitUndo=nil
    p.menu={id=serial,ticket=p.ticket,issuer=issuer,expires=os.time()+3600}
    p.logout=nil
    TriggerClientEvent('bm_appearance:pedMenu',id,p.ticket,serial,row,{defaults=rules.defaults,disabled=rules.disabled,editing=rules.editing,inventoryOnly=rules.inventoryOnly,outfitAutosave=rules.outfitAutosave,uniforms=BMStores.options(id)})
end
RegisterCommand('pedmenu',openPedMenu,BMConfig.pedMenuRequireAce)
RegisterNetEvent('bm_appearance:pedCancel',function(id)
    local p=sessions[tonumber(source)]
    if p and p.menu and p.menu.id==id then p.menu=nil end
end)

rules.inventoryOnly=inventory
rules.outfitAutosave=not inventory and BMConfig.clothingAfterEntry~='external'
if inventory then
    for id,choices in pairs(rules.defaults or {}) do rules.defaults[id]=cosmetic(choices) end
end
local function retailOpen(sourceId,wardrobe)
    local src=tonumber(sourceId)
    local p=sessions[src]
    local function hint(text) TriggerClientEvent('bm_appearance:pedHint',src,text) end
    if not p or not p.active or not p.ticket or not p.owner or inventory or not rules.editing or BMConfig.clothingAfterEntry~='creator' then return hint('Select a character in creator clothing mode.') end
    if p.menu and os.time()<p.menu.expires then return hint('Close the current editor first.') end
    local _,slots=list(p.owner)
    local row=slots[p.active.slot]
    if not row or row.archived or row.citizen_id~=p.active.citizen_id or not row.preset then return end
    local offer,s,r,reason=BMStores.offer(src,row,items,wardrobe)
    if not offer then return hint(reason or 'Stand at the shop counter or fitting room.') end
    serial=serial+1
    p.menu={id=serial,ticket=p.ticket,expires=os.time()+900,offer=offer,site=s and s.id,point=r,wardrobe=wardrobe}
    p.outfitUndo,p.logout=nil,nil
    local limited={editing=true,disabled=rules.disabled,defaults={},outfitAutosave=false,inventoryOnly=false,retail=offer,uniforms=BMStores.options(src)}
    TriggerClientEvent('bm_appearance:pedMenu',src,p.ticket,serial,row,limited)
end
RegisterNetEvent('bm_appearance:openDesk',function()
    local src=tonumber(source)
    if src and src>0 then retailOpen(src,false) end
end)
RegisterCommand('bmshop',function(src) retailOpen(src,false) end,false)
RegisterCommand('bmwardrobe',function(src) retailOpen(src,true) end,false)

local function handle(p,d)
    local owner=GetPlayerIdentifierByType(p.src,'license')
    if not owner or owner=='' then return {ok=false,loading=true,error='Waiting for player identity.'} end
    if p.owner and p.owner~=owner then return fail('Session changed. Reconnect.') end
    p.owner=owner
    local action=d.action
    local grant=p.menu
    local shop=grant and grant.offer
    if shop and (action=='bmBuy' or action=='bmSet' or action=='pedSave' or action=='saveOutfit' or action=='saveBody' or action=='cancelOutfit') then
        if grant.id~=d.menu or not p.active or grant.ticket~=p.ticket or os.time()>=grant.expires or
            d.slot~=p.active.slot or not BMStores.valid(p.src,grant) then return fail('Shop session expired or out of range.') end
        if action=='bmBuy' or action=='bmSet' then
            local _,slots=list(owner)
            local current=slots[d.slot]
            if not current or current.archived or current.citizen_id~=p.active.citizen_id then return fail('Character changed.') end
            if action=='bmBuy' then
                return current.preset and BMStores.buy(p.src,current,grant,d.items or d.item,items,available(current.preset),rules) or fail('Unavailable at this location.')
            end
            if not shop.room then return fail('Use your wardrobe.') end
            if not d.remove and current.travelWear then
                if not BMStores.ownsWorn then return fail("This outfit needs the optional wardrobe module.") end
                local ownership=BMStores.read(current)
                for slot,id in pairs(current.travelWear) do
                    if current.wear[slot]==id and not BMStores.ownsWorn(ownership,current,id) then
                        return fail('Move unclaimed clothing into the bag and store it before saving this outfit.')
                    end
                end
            end
            return BMStores.set(p.src,current,d.name,d.remove) or fail('Name the outfit.')
        end
        if action~='pedSave' then return fail('Use Finish in shops.') end
    end
    local bodyEdit=action=='saveBody'
    local outfitEdit=bodyEdit or action=='saveOutfit' or action=='cancelOutfit'
    local liveEdit=action=='pedSave' or (outfitEdit and (p.active~=nil or d.menu~=nil))
    if liveEdit then
        local grant=p.menu
        if not grant or not p.active or grant.id~=d.menu or grant.ticket~=p.ticket or
            d.slot~=p.active.slot or os.time()>=grant.expires or (not grant.offer and not authorised(grant.issuer,p.src)) then
            return fail('Editor permission expired. Cancel and reopen /pedmenu.')
        end
        if not outfitEdit then action='appearance' end
    elseif p.active then
        if action=='enter' and p.ticket==d.ticket and p.active.slot==d.slot then return {ok=true,entered=p.active} end
        return fail('Log out before changing characters.')
    end
    local rows,slots,rawProfiles=list(owner)
    if action=='bmHistory' then
        local row=slots[d.slot]
        if not row or row.archived or not rules.editing then return fail('Unavailable') end
        return {ok=true,history=BMStores.read(row).history}
    end
    if action=='warmModels' then
        local ids,seen={},{}
        for _,entry in ipairs(rows) do
            if entry.preset and not entry.archived and not seen[entry.preset] then
                seen[entry.preset]=true
                table.insert(ids,entry.slot==entry.last_slot and 1 or #ids+1,entry.preset)
            end
        end
        return {ok=true,models=ids}
    end
    if action=='open' then
        if BMStores.syncDuty then BMStores.syncDuty(p.src) end
        local scopeKey='bm_draft_scope_'..owner
        local scope=GetResourceKvpString(scopeKey)
        if not scope or scope=='' then
            scope=tostring(os.time())..'-'..tostring(math.random(1000000,9999999))
            SetResourceKvp(scopeKey,scope)
        end
        if BMConfig.spawnSelector and BMConfig.lastLocation then
            for _,row in ipairs(rows) do
                if not row.archived then
                    local point=lastPosition(row.citizen_id)
                    if point then row.lastPosition={x=point.x,y=point.y} end
                end
            end
        end
        p.outfitUndo=nil
        return {ok=true,rows=rows,active=rows[1] and rows[1].last_slot,rules={permanentDelete=not adapter,draftScope=scope,defaults=rules.defaults,disabled=rules.disabled,editing=rules.editing,inventoryOnly=rules.inventoryOnly,outfitAutosave=rules.outfitAutosave,uniforms=BMStores.options(p.src)}}
    end
    local slot=type(d.slot)=='number' and math.tointeger(d.slot)
    if not slot or slot<1 or slot>BMConfig.maxCharacters then return fail('Choose a valid character slot.') end
    local row=slots[slot]
    if row and not liveEdit and not BMConfig.allowReEdit and (outfitEdit or action=='appearance') then
        return fail('Editing saved characters is disabled.')
    end
    if liveEdit and (not row or row.citizen_id~=p.active.citizen_id) then return fail('Character changed.') end
    if row and row.archived and not (not adapter and action=='deleteCharacter' and d.archived==true) then
        return fail('This character is archived.')
    end
    if outfitEdit then
        -- Body and wardrobe share a revision and Cancel snapshot. Neither
        -- request commits the other draft, identity, description or model.
        if not rules.editing or (action=='saveOutfit' and not rules.outfitAutosave) or not row or
            row.citizen_id~=d.citizen or not row.preset or row.preset~=d.preset then
            return fail('Saving is unavailable for this character.')
        end
        local undo=p.outfitUndo
        local continuing=undo and undo.citizen==row.citizen_id and undo.menu==d.menu
            and undo.base==d.base and undo.revision==row.revision
        local cancel=action=='cancelOutfit'
        if cancel and not continuing then
            if row.revision==d.base then return {ok=true,revision=row.revision} end
            return fail('Appearance changed elsewhere. Reload the character.')
        end
        if not cancel and (d.revision~=row.revision or (not continuing and d.base~=row.revision)) then
            return fail('Appearance changed elsewhere. Reload the character.')
        end
        local encoded,profile
        if cancel then
            encoded=undo.original
            profile=json.decode(encoded)
        else
            local measurements,wear
            if bodyEdit then
                measurements=validBody(d.body)
                if not measurements then return fail('Invalid body measurements.') end
            else
                wear=outfit(available(row.preset),d.wear,false,row.wear)
                if not wear or not BMStores.allowed(p.src,wear,row.wear,items) then return fail('Restricted or incompatible clothing selection.') end
            end
            local raw=adapter and {appearance=rawProfiles[slot]} or query([[SELECT appearance FROM creator_characters
                WHERE account=? AND slot=? AND revision=? AND archived=0]],{row.account_id,slot,row.revision})[1]
            if not raw then return fail('Reload the character before editing.') end
            if not continuing then
                undo={original=raw.appearance,citizen=row.citizen_id,menu=d.menu,base=d.base}
            end
            profile=json.decode(raw.appearance)
            if bodyEdit then
                profile.body=measurements
            else
                profile.wear=wear
                profile.hair=hairOf(d.hair) or profile.hair
                profile.styles=stylesOf(d.styles) or profile.styles
                if BMConfig.fastLoad==true and BMOutfit.enabled() and not BMOutfit.validate(d.outfit,available(row.preset).model,wear) then
                    return fail('Incomplete outfit. Reload your preview before saving.')
                end
                if not BMOutfit.store(profile,d.outfit,available(row.preset),json.decode(raw.appearance)) then
                    return fail('The outfit did not preserve your saved body. Reload the model before saving.')
                end
            end
            encoded=json.encode(profile)
        end
        if not cancel then BMStores.archive(row) end
        local saved
        if adapter then
            saved=commit('update',owner,slot,row,encoded)
        else
            saved=query([[UPDATE creator_characters SET appearance=?,revision=revision+1
            WHERE account=? AND slot=? AND revision=? AND archived=0 RETURNING revision]],
            {encoded,row.account_id,slot,row.revision})[1]
        end
        if not saved then return fail('Could not confirm appearance save.') end
        p.entry=nil
        undo.revision=saved.revision
        if cancel then p.outfitUndo=nil else p.outfitUndo=undo end
        if liveEdit then
            local active=p.active.appearance
            if bodyEdit or cancel then active.body=profile.body end
            active.outfit,active.revision=profile.outfit,saved.revision
            -- Inventory mode only autosaves body, so Cancel must not reintroduce a legacy outfit.
            if not bodyEdit and not inventory then active.wear,active.hair,active.styles=profile.wear,profile.hair,profile.styles end
        end
        return {ok=true,revision=saved.revision}
    end
    if action=='create' or action=='appearance' then
        if not BMConfig.showDescription then d.description='' end
        local model=type(d.preset)=='string' and available(d.preset)
        if model and model.savedOnly and (action=='create' or not row or row.preset~=model.id) then
            return fail('Select a model from the current catalogue.')
        end
        local choices=inventory and cosmetic(d.wear) or d.wear or {}
        local wear=model and outfit(model,choices,false,row and row.preset==model.id and row.wear)
        -- Retain existing saved looks while the UI is retired.
        local looks=row and row.looks or {}
        if not wear or not looks or not valid(d.description or '',160) then return fail('Check the appearance and description.') end
        if not BMStores.allowed(p.src,wear,row and row.wear,items) then return fail('Restricted uniform or incompatible pieces.') end
        if liveEdit and shop then
            if model.id~=row.preset then return fail('Character cannot change in store.') end
            local state=BMStores.read(row)
            local owned=state.owned
            local savedSet={}
            if shop.room then
                for _,set in ipairs(state.sets) do
                    if set.id==row.preset then
                        for k,id in pairs(set.wear or {}) do savedSet[k..'/'..id]=true end
                    end
                end
            end
            for k,id in pairs(wear) do
                if id~='off' and id~=(row.wear or {})[k] then
                    local uniform=items[id] and items[id].uniform
                    if not (shop.room and (uniform or savedSet[k..'/'..id])) and (not owned[id] or (not shop.room and not shop.prices[id])) then
                        return fail('Purchase the selected piece first or restore your outfit.')
                    end
                end
            end
            -- Keep protected data unchanged. Never restore stale style keys for a different item.
            d.body,d.hair,d.description=row.body,row.hair,row.description
            -- Only copy the selected purchased hair and tint. Keep other saved kit data intact.
            if shop.salon then
                local profile=hairOf(row.hair) or {}
                for _,key in ipairs({'Hair','Hair colour'}) do
                    if wear[key]~=(row.wear or {})[key] then
                        profile[key]=wear[key] and (wear[key]..'44E21C90') or nil
                    end
                end
                d.hair=profile
            end
            d.styles=BMStores.shopStyles(shop,row.styles,stylesOf(d.styles),wear)
        end
        local body=row and row.body
        if d.body~=nil then
            body=validBody(d.body)
            if not body then return fail('Invalid body measurements.') end
        end
        local styles=stylesOf(d.styles) or (row and row.preset==model.id and row.styles or nil)
        local hair=hairOf(d.hair) or (row and row.preset==model.id and row.hair or nil)
        if liveEdit and shop and shop.salon then hair=hairOf(d.hair) end
        local profile={body=body,hair=hair,styles=styles,bm_ped=model.id,wear=wear,looks=looks,description=BMConfig.showDescription and (d.description or '') or
            (row and json.decode(rawProfiles[slot]).description or 'Enable showDescription in config file'),created=row and row.created or os.time()}
        if inventory then
            styles=cosmeticStyles(styles,wear,hair)
            profile.styles,profile.cosmetics,profile.wear,profile.looks=styles,wear,nil,nil
            -- Retain the previous Creator snapshot for manual rollback. Never equip it.
            if row then
                local old=json.decode(rawProfiles[slot])
                profile.creatorSnapshot=old.creatorSnapshot
                if not profile.creatorSnapshot and (old.wear or old.looks or old.styles) then
                    profile.creatorSnapshot={bm_ped=old.bm_ped or old.jdm_ped,wear=old.wear,looks=old.looks,styles=old.styles}
                end
            end
        end
        if row and row.travelWear then
            if not BMStores.ownsWorn then return fail("Restore the wardrobe module before editing unclaimed clothing.") end
            local ownership=BMStores.read(row)
            for k,id in pairs(row.travelWear) do
                if row.wear[k]==id and not BMStores.ownsWorn(ownership,row,id) then
                    if wear[k]~=id then return fail('Move your unclaimed piece to the bag before changing it here.') end
                    profile.travelWear=profile.travelWear or {}
                    profile.travelWear[k]=id
                end
            end
        end
        local prior=row and row.preset==model.id and json.decode(rawProfiles[slot]) or nil
        if BMConfig.fastLoad==true and BMOutfit.enabled() and not BMOutfit.validate(d.outfit,model.model,wear) then
            return fail('Incomplete outfit. Reload your preview before saving.')
        end
        if not BMOutfit.store(profile,d.outfit,model,prior) then
            return fail('Your saved body changed during fitting. Reload the model before saving.')
        end
        styles=profile.styles
        local encoded=json.encode(profile)
        local ok
        if action=='create' then
            if row or not valid(d.first_name,24) or not valid(d.last_name,24) or utf8.len(d.first_name)<2 or utf8.len(d.last_name)<2 or not d.first_name:find('%S') or not d.last_name:find('%S') then
                return fail('Choose an empty slot and enter both names.')
            end
            if adapter then
                ok=commit('create',owner,slot,nil,encoded,d)
            else
                ok=VimpDbTransaction({
                {'INSERT INTO creator_accounts(owner) VALUES(?) ON CONFLICT(owner) DO NOTHING',{owner}},
                {'INSERT INTO creator_characters(account,slot,first_name,last_name,appearance) VALUES((SELECT id FROM creator_accounts WHERE owner=?),?,?,?,?)',
                    {owner,slot,d.first_name,d.last_name,encoded}}
                })
            end
        else
            if not rules.editing or not row or row.revision~=d.revision then return fail('Reload the character before editing.') end
            BMStores.archive(row)
            if adapter then
                ok=commit('update',owner,slot,row,encoded)
            else
                ok=#query([[UPDATE creator_characters SET appearance=?,revision=revision+1
                WHERE account=? AND slot=? AND revision=? AND archived=0 RETURNING id]],{encoded,row.account_id,slot,row.revision})==1
            end
        end
        if not ok then return fail('Save could not be confirmed. Reload the slots.') end
        p.entry,p.outfitUndo=nil,nil
        if liveEdit then
            p.menu=nil
            p.active.appearance={bm_ped=model.id,wear=wear,body=body,hair=hair,styles=styles,outfit=profile.outfit,citizen_id=row.citizen_id,revision=row.revision+1}
            shareBody(p)
            return {ok=true,saved=slot,updated=p.active.appearance}
        end
        return {ok=true,saved=slot}
    end
    if not row then return fail('Select a saved character.') end
    if adapter and action=='archive' and d.confirm==true and d.citizen==row.citizen_id then
        p.entry=nil
        return {ok=commit('archive',owner,slot,row)~=nil}
    end
    -- A stale archive request must never become permission to permanently delete.
    if not adapter and action=='deleteCharacter' then
        if d.confirm~=true or d.citizen~=row.citizen_id or d.revision~=row.revision or (d.archived==true)~=row.archived then
            return fail('Character changed. Reload the slots before deleting.')
        end
        for _,session in pairs(sessions) do
            if session.active and session.active.citizen_id==row.citizen_id then
                return fail('Log out of this character before deleting it.')
            end
        end
        local id=row.citizen_id-99
        local deleted=VimpDbTransaction({
            {[[DELETE FROM creator_characters WHERE id=? AND account=? AND slot=? AND revision=? AND archived=?
                AND account=(SELECT id FROM creator_accounts WHERE owner=?)]],{id,row.account_id,slot,row.revision,row.archived and 1 or 0,owner}},
            {[[UPDATE creator_accounts SET last_slot=NULL WHERE changes()=1 AND id=? AND owner=? AND last_slot=?]],
                {row.account_id,owner,slot}}
        })
        if not deleted or #query('SELECT id FROM creator_characters WHERE id=?',{id})~=0 then
            return fail('Deletion could not be confirmed. Reload the slots.')
        end
        p.entry,p.outfitUndo=nil,nil
        DeleteResourceKvp(positionKey(row.citizen_id))
        BMStores.forget(row)
        if BMStores.deleteBag then BMStores.deleteBag(row.citizen_id) end
        return {ok=true}
    end
    if action=='prepare' then
        local dest
        if BMConfig.spawnSelector then
            if d.destination=='__last' and BMConfig.lastLocation then
                dest=lastPosition(row.citizen_id)
                if not dest then return fail('Last location unavailable. Choose another spawn.') end
            else
                dest=BMConfig.find(BMConfig.spawns,d.destination)
            end
        else
            dest=BMConfig.fixedSpawn
            if BMConfig.spawnMode=='last' then
                dest=lastPosition(row.citizen_id) or dest
            end
        end
        if not dest or not row.preset then return fail('Choose an appearance and a valid spawn.') end
        serial=serial+1
        p.entry={id=serial,slot=slot,revision=row.revision,citizen=row.citizen_id}
        return {ok=true,ticket=serial,preset=row.preset,outfit=row.outfit,citizen_id=row.citizen_id,revision=row.revision,body=row.body,hair=row.hair,styles=row.styles,wear=row.wear,destination=dest.id,spawnPoint=dest}
    end
    if action=='enter' and p.entry and p.entry.id==d.ticket and p.entry.slot==slot and p.entry.revision==row.revision then
        if p.entry.citizen~=row.citizen_id then return fail('Character changed.') end
        if adapter then
            if not commit('select',owner,slot,row) then return fail('Could not select character.') end
        elseif #query('UPDATE creator_accounts SET last_slot=? WHERE id=? AND owner=? RETURNING id',{slot,row.account_id,owner})~=1 then return fail('Could not select character.') end
        -- Backfill only the validated ticket's current revision. Cache writes cannot block entry.
        if not row.outfit and d.outfit and BMOutfit.enabled() then
            local ok,err=pcall(function()
                local profile=json.decode(rawProfiles[slot])
                if not BMOutfit.store(profile,d.outfit,available(row.preset),profile) or not profile.outfit then return end
                local encoded=json.encode(profile)
                local saved
                if adapter then saved=commit('update',owner,slot,row,encoded)
                else
                    saved=query([[UPDATE creator_characters SET appearance=?,revision=revision+1
                        WHERE account=? AND slot=? AND revision=? AND archived=0 RETURNING revision]],
                        {encoded,row.account_id,slot,row.revision})[1]
                end
                if saved then row.outfit,row.revision=profile.outfit,saved.revision end
            end)
            if not ok then print('[BM3] Skipped optional outfit backfill') end
        end
        p.active={citizen_id=row.citizen_id,slot=slot,account_id=row.account_id,first_name=row.first_name,last_name=row.last_name,
            appearance={body=row.body,hair=row.hair,styles=row.styles,bm_ped=row.preset,wear=row.wear,outfit=row.outfit,citizen_id=row.citizen_id,revision=row.revision}}
        p.ticket,p.entry,p.outfitUndo=d.ticket,nil,nil
        SetPlayerRoutingBucket(p.src,p.bucket)
        shareBody(p)
        TriggerEvent('bm_appearance:characterSelected',p.src,row.citizen_id)
        return {ok=true,entered=p.active}
    end
    return fail('Choose the character and spawn again.')
end
RegisterNetEvent('bm_appearance:characterRequest',function(id,data)
    local src=tonumber(source)
    if not src or type(id)~='number' or type(data)~='table' then return end
    local p=sessions[src]
    if not p then return TriggerClientEvent('bm_appearance:characterResponse',src,id,{ok=false,loading=true}) end
    local ok,result=pcall(handle,p,data)
    if not ok then print('[bm_appearance] Request failed. Check character storage and data.') end
    if sessions[src]==p then TriggerClientEvent('bm_appearance:characterResponse',src,id,ok and result or fail('Could not complete character request. Reload slots.')) end
end)
local function requestLogout(src)
    local p=sessions[tonumber(src)]
    if p and p.active and not (p.menu and os.time()<p.menu.expires) then
        p.logout=p.ticket
        TriggerClientEvent('bm_appearance:checkLogout',p.src,p.ticket)
    end
end
RegisterCommand('logout',requestLogout,false)
RegisterNetEvent('bm_appearance:requestLogout',function() requestLogout(source) end)
local function confirmLogout(ticket)
    local p=sessions[tonumber(source)]
    if not p or not p.active or not ticket or ticket~=p.logout or ticket~=p.ticket then return end
    pcall(rememberPosition,p)
    clearBody(p.src)
    local citizen=p.active.citizen_id
    p.active,p.logout,p.ticket,p.menu=nil,nil,nil,nil
    p.bucket=GetPlayerRoutingBucket(p.src) or 0
    SetPlayerRoutingBucket(p.src,BMConfig.bucketBase+p.src)
    TriggerEvent('bm_appearance:characterDeselected',p.src,citizen)
    TriggerClientEvent('bm_appearance:backToSlots',p.src,ticket)
end
RegisterNetEvent('bm_appearance:confirmLogout',confirmLogout)
exports('GetSelectedCharacter',function(src)
    local p=sessions[tonumber(src)]
    if p and p.active then return json.decode(json.encode(p.active)) end
end)
-- A refresh is a notification for the currently selected Citizen, never an item grant.
exports('RefreshInventory',function(src,citizen)
    local p=sessions[tonumber(src)]
    if not p or not p.active or p.active.citizen_id~=citizen or p.menu or not p.ticket then return false end
    TriggerClientEvent('bm_appearance:inventoryRefresh',p.src,p.ticket,citizen,'refresh')
    return true
end)
if BMStores.startTravel and not adapter and BMConfig.clothingAfterEntry=='creator' then
    local loaded,err=pcall(BMStores.startTravel,sessions,items,rules,list,available,outfit)
    if loaded then print('[BM3] Travel bag and NPC clothing ready')
    else print('[BM3] Travel setup failed',err) end
end
print(adapter and '[bm_appearance] Framework character adapter configured' or '[bm_appearance] Standalone character storage ready')

