local items, groups = {}, {}
for _, item in ipairs(json.decode(assert(LoadResourceFile(GetCurrentResourceName(),'ui/wardrobe.json')))) do
    items[item.id] = item
    groups[item.group] = true
end
local key = 'creator_rules_v1'
local rules = json.decode(GetResourceKvpString(key) or '{"disabled":{},"defaults":{},"editing":true}')
-- Legacy saves stored several layers under a single wardrobe key.
local oldSlot={Shirts='top',Sweatshirts='top',Hoodies='top',Jackets='top',Vests='top',
    Shorts='bottom',Skirts='bottom',Leggings='bottom',Helmets='Hats'}
-- Reconcile old multi-selection saves consistently, independent of Lua table order.
local rank={top=1,Shirts=2,Sweatshirts=1,Hoodies=2,Vests=3,outer=4}
local function outfit(preset, choices, reading)
    if type(choices) ~= 'table' then return nil end
    local result, count, selected = {}, 0, {}
    local sex = preset.group == 'Men' and 1 or 2
    for keyName, id in pairs(choices) do
        local slot=keyName
        if JDMEntry.removalSlot(slot) then
            if id ~= 'off' then return nil end
        else
            local item = items[id]
            if item and oldSlot[item.group]==slot then slot=item.slot end
            if result[slot] or not item or item.slot ~= slot or rules.disabled[item.group] or rules.disabled[id]
                or (item.sex ~= 0 and item.sex ~= sex) then return nil end
            if item.layer then
                local prior=selected[item.layer]
                if prior then
                    if not reading then return nil end
                    if rank[slot]>rank[prior] then result[prior]=nil else slot=prior id=result[prior] end
                end
                selected[item.layer]=slot
            end
            count = count + 1
            if count > 16 then return nil end
        end
        result[slot] = id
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
        local p = type(name)=='string' and JDMEntry.find(JDMEntry.presets,look.id)
        local pieces = p and not rules.disabled[p.id] and outfit(p,look.wear,reading)
        if pieces and #name<=96 and utf8.len(name) and utf8.len(name)<=24 and name:find('%S') and not name:find('%c') then
            output[#output+1]={id=p.id,name=name,wear=pieces,styles=stylesOf(look.styles)}
        elseif not reading then return nil end
    end
    table.sort(output,function(a,b) return a.name<b.name end)
    return output
end

local function available(id)
    return not rules.disabled[id] and JDMEntry.find(JDMEntry.presets,id)
end

-- Private tables in VI:MP's own SQLite file. No framework or economy tables.
local query=VimpDbQuery
query([[CREATE TABLE IF NOT EXISTS creator_accounts(
 id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL UNIQUE, last_slot INTEGER)]])
query([[CREATE TABLE IF NOT EXISTS creator_characters(
 id INTEGER PRIMARY KEY AUTOINCREMENT, account INTEGER NOT NULL REFERENCES creator_accounts(id),
 slot INTEGER NOT NULL CHECK(slot BETWEEN 1 AND 5), first_name TEXT NOT NULL, last_name TEXT NOT NULL,
 appearance TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1, archived INTEGER NOT NULL DEFAULT 0,
 UNIQUE(account,slot))]])
local sessions,serial={},0
local function join(id)
    local src=tonumber(id)
    if not src or sessions[src] then return end
    local bucket=GetPlayerRoutingBucket(src) or 0
    if bucket==JDMEntry.bucketBase+src then bucket=0 end
    sessions[src]={src=src,bucket=bucket}
    SetPlayerRoutingBucket(src,JDMEntry.bucketBase+src)
end
AddEventHandler('playerJoining',function() join(source) end)

AddEventHandler('onResourceStop',function(res)
    if res~=GetCurrentResourceName() then return end
    for src,p in pairs(sessions) do
        if GetPlayerRoutingBucket(src)==JDMEntry.bucketBase+src then SetPlayerRoutingBucket(src,p.bucket) end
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
            if body then TriggerClientEvent('jdm_creator:body',id,p.src,body) end
            local theirs=other.active.appearance.body
            if theirs then TriggerClientEvent('jdm_creator:body',p.src,id,theirs) end
        end
    end
end
local function clearBody(src)
    TriggerClientEvent('jdm_creator:body',-1,src,false)
end

-- Refresh both directions on a routing change. Only send saved bodies,
-- never pending edits, and tell former peers to release the old copy.
local function refreshBuckets()
    for src,p in pairs(sessions) do
        if p.active and p.sharedBucket~=GetPlayerRoutingBucket(src) then
            for id,peer in pairs(sessions) do
                if peer~=p and peer.active and peer.sharedBucket==p.sharedBucket then
                    TriggerClientEvent('jdm_creator:body',id,src,false)
                    TriggerClientEvent('jdm_creator:body',src,id,false)
                end
            end
            shareBody(p)
        end
    end
end
CreateThread(function()
    while true do
        Wait(1500)
        refreshBuckets()
    end
end)

AddEventHandler('playerDropped',function()
    local src=tonumber(source)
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
    local rows=query([[SELECT a.id AS account_id,a.last_slot,c.id+99 AS citizen_id,c.slot,c.first_name,c.last_name,
        c.appearance,c.revision,c.archived FROM creator_accounts a JOIN creator_characters c ON c.account=a.id
        WHERE a.owner=? ORDER BY c.slot]],{owner})
    local bySlot={}
    for _,row in ipairs(rows) do
        row.archived=tonumber(row.archived)==1
        local profile=json.decode(row.appearance)
        local model=available(profile.jdm_ped)
        row.body=validBody(profile.body)
        row.hair=hairOf(profile.hair)
        row.styles=stylesOf(profile.styles)
        row.preset=model and model.id
        row.wear=model and outfit(model,profile.wear or {},true) or {}
        row.looks=looksOf(profile.looks or {},true) or {}
        row.created,row.description=profile.created,profile.description
        row.appearance=nil
        bySlot[row.slot]=row
    end
    return rows,bySlot
end
-- A restricted command grants one edit of the currently selected character.
-- Retain the issuer session too so a reused player ID cannot inherit permission.
local function authorised(issuer)
    return issuer==0 or (issuer and sessions[issuer.src]==issuer and
        IsPlayerAceAllowed(issuer.src,'command.pedmenu'))
end
local function openPedMenu(sourceId,args)
    local src=tonumber(sourceId)
    local issuer=src==0 and 0 or sessions[src]
    if not authorised(issuer) then return end
    local function hint(message)
        if src==0 then print(message) else TriggerClientEvent('jdm_creator:pedHint',src,message) end
    end
    local id=src
    if args[1] then
        if args[2] or not tostring(args[1]):match('^%d+$') then return hint('Use /pedmenu [player ID].') end
        id=tonumber(args[1])
    end
    local p=sessions[id]
    if not p or not p.active or not p.ticket or not p.owner then return hint('Choose an online player with an active character.') end
    if not rules.editing then return hint('Character editing is disabled.') end
    local _,slots=list(p.owner)
    local row=slots[p.active.slot]
    if not row or row.archived or row.citizen_id~=p.active.citizen_id or not row.preset then return hint('Character unavailable.') end
    if p.menu and authorised(p.menu.issuer) and os.time()<p.menu.expires then return hint('This player already has the editor open.') end
    serial=serial+1
    p.menu={id=serial,ticket=p.ticket,issuer=issuer,expires=os.time()+3600}
    p.logout=nil
    TriggerClientEvent('jdm_creator:pedMenu',id,p.ticket,serial,row,rules)
end
RegisterCommand('pedmenu',openPedMenu,true)
RegisterNetEvent('jdm_creator:pedCancel',function(id)
    local p=sessions[tonumber(source)]
    if p and p.menu and p.menu.id==id then p.menu=nil end
end)

local function handle(p,d)
    local owner=GetPlayerIdentifierByType(p.src,'license')
    if not owner or owner=='' then return {ok=false,loading=true,error='Waiting for player identity.'} end
    if p.owner and p.owner~=owner then return fail('Session changed. Reconnect.') end
    p.owner=owner
    local action=d.action
    local liveEdit=action=='pedSave'
    if liveEdit then
        local grant=p.menu
        if not grant or not p.active or grant.id~=d.menu or grant.ticket~=p.ticket or
            d.slot~=p.active.slot or os.time()>=grant.expires or not authorised(grant.issuer) then
            return fail('Editor permission expired. Cancel and reopen /pedmenu.')
        end
        action='appearance'
    elseif p.active then
        if action=='enter' and p.ticket==d.ticket and p.active.slot==d.slot then return {ok=true,entered=p.active} end
        return fail('Log out before changing characters.')
    end
    local rows,slots=list(owner)
    if action=='open' then
        return {ok=true,rows=rows,active=rows[1] and rows[1].last_slot,rules=rules}
    end
    local slot=type(d.slot)=='number' and math.tointeger(d.slot)
    if not slot or slot<1 or slot>5 then return fail('Choose a valid character slot.') end
    local row=slots[slot]
    if liveEdit and (not row or row.citizen_id~=p.active.citizen_id) then return fail('Character changed.') end
    if row and row.archived then return fail('This character is archived.') end
    if action=='create' or action=='appearance' then
        local model=type(d.preset)=='string' and available(d.preset)
        local wear=model and outfit(model,d.wear or {})
        -- Retain existing saved looks while the UI is retired.
        local looks=row and row.looks or {}
        if not wear or not looks or not valid(d.description or '',160) then return fail('Check the appearance and description.') end
        local body=row and row.body
        if d.body~=nil then
            body=validBody(d.body)
            if not body then return fail('Invalid body measurements.') end
        end
        local styles=stylesOf(d.styles) or (row and row.preset==model.id and row.styles or nil)
        local hair=hairOf(d.hair) or (row and row.preset==model.id and row.hair or nil)
        local encoded=json.encode({body=body,hair=hair,styles=styles,jdm_ped=model.id,wear=wear,looks=looks,description=d.description or '',created=row and row.created or os.time()})
        local ok
        if action=='create' then
            if row or not valid(d.first_name,24) or not valid(d.last_name,24) or utf8.len(d.first_name)<2 or utf8.len(d.last_name)<2 or not d.first_name:find('%S') or not d.last_name:find('%S') then
                return fail('Choose an empty slot and enter both names.')
            end
            ok=VimpDbTransaction({
                {'INSERT INTO creator_accounts(owner) VALUES(?) ON CONFLICT(owner) DO NOTHING',{owner}},
                {'INSERT INTO creator_characters(account,slot,first_name,last_name,appearance) VALUES((SELECT id FROM creator_accounts WHERE owner=?),?,?,?,?)',
                    {owner,slot,d.first_name,d.last_name,encoded}}
            })
        else
            if not rules.editing or not row or row.revision~=d.revision then return fail('Reload the character before editing.') end
            ok=#query([[UPDATE creator_characters SET appearance=?,revision=revision+1
                WHERE account=? AND slot=? AND revision=? AND archived=0 RETURNING id]],{encoded,row.account_id,slot,row.revision})==1
        end
        if not ok then return fail('Save could not be confirmed. Reload the slots.') end
        p.entry=nil
        if liveEdit then
            p.menu=nil
            p.active.appearance={jdm_ped=model.id,wear=wear,body=body,hair=hair,styles=styles}
            shareBody(p)
            return {ok=true,saved=slot,updated=p.active.appearance}
        end
        return {ok=true,saved=slot}
    end
    if not row then return fail('Select a saved character.') end
    if action=='archive' and d.confirm==true and d.citizen==row.citizen_id then
        local changed=query('UPDATE creator_characters SET archived=1 WHERE account=? AND slot=? AND archived=0 RETURNING id',{row.account_id,slot})
        p.entry=nil
        return {ok=#changed==1}
    end
    if action=='prepare' then
        local dest=JDMEntry.find(JDMEntry.spawns,d.destination)
        if not dest or not row.preset then return fail('Choose an appearance and a valid spawn.') end
        serial=serial+1
        p.entry={id=serial,slot=slot,revision=row.revision}
        return {ok=true,ticket=serial,preset=row.preset,body=row.body,hair=row.hair,styles=row.styles,wear=row.wear,destination=dest.id}
    end
    if action=='enter' and p.entry and p.entry.id==d.ticket and p.entry.slot==slot and p.entry.revision==row.revision then
        if #query('UPDATE creator_accounts SET last_slot=? WHERE id=? AND owner=? RETURNING id',{slot,row.account_id,owner})~=1 then return fail('Could not select character.') end
        p.active={citizen_id=row.citizen_id,slot=slot,account_id=row.account_id,first_name=row.first_name,last_name=row.last_name,
            appearance={body=row.body,hair=row.hair,styles=row.styles,jdm_ped=row.preset,wear=row.wear}}
        p.ticket,p.entry=d.ticket,nil
        SetPlayerRoutingBucket(p.src,p.bucket)
        shareBody(p)
        TriggerEvent('jdm_creator:characterSelected',p.src,row.citizen_id)
        return {ok=true,entered=p.active}
    end
    return fail('Choose the character and spawn again.')
end
RegisterNetEvent('jdm_creator:characterRequest',function(id,data)
    local src=tonumber(source)
    if not src or type(id)~='number' or type(data)~='table' then return end
    local p=sessions[src]
    if not p then return TriggerClientEvent('jdm_creator:characterResponse',src,id,{ok=false,loading=true}) end
    local ok,result=pcall(handle,p,data)
    if not ok then print('[jdm_creator] Request failed. Check SQLite and character data.') end
    if sessions[src]==p then TriggerClientEvent('jdm_creator:characterResponse',src,id,ok and result or fail('Could not complete character request. Reload slots.')) end
end)
local function requestLogout(src)
    local p=sessions[tonumber(src)]
    if p and p.active and not (p.menu and os.time()<p.menu.expires) then
        p.logout=p.ticket
        TriggerClientEvent('jdm_creator:checkLogout',p.src,p.ticket)
    end
end
RegisterCommand('logout',requestLogout,false)
RegisterNetEvent('jdm_creator:requestLogout',function() requestLogout(source) end)
local function confirmLogout(ticket)
    local p=sessions[tonumber(source)]
    if not p or not p.active or not ticket or ticket~=p.logout or ticket~=p.ticket then return end
    clearBody(p.src)
    local citizen=p.active.citizen_id
    p.active,p.logout,p.ticket,p.menu=nil,nil,nil,nil
    p.bucket=GetPlayerRoutingBucket(p.src) or 0
    SetPlayerRoutingBucket(p.src,JDMEntry.bucketBase+p.src)
    TriggerEvent('jdm_creator:characterDeselected',p.src,citizen)
    TriggerClientEvent('jdm_creator:backToSlots',p.src,ticket)
end
RegisterNetEvent('jdm_creator:confirmLogout',confirmLogout)
exports('GetSelectedCharacter',function(src)
    local p=sessions[tonumber(src)]
    if p and p.active then return json.decode(json.encode(p.active)) end
end)
print('[jdm_creator] Standalone character storage ready')

