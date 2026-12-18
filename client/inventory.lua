-- Client-only visual integration. No resource event here grants an inventory item.
function BMConfig.installInventory(api)
    local busy=false
    local function hex(s)
        if type(s)=='string' and #s==8 and s:match('^%x+$') then return tonumber(s,16) end
    end
    local function fmt(n) return ('%08X'):format(n & 0xffffffff) end
    local function snapshot()
        local state=api.read()
        for slot in pairs(api.anatomy) do
            if not state[slot] then return nil,'incomplete_body' end
        end
        return state
    end
    local function result(citizen,state)
        local pieces={}
        for slot,part in pairs(state) do
            local code=fmt(slot)
            if BMConfig.removable[code] or BMConfig.underwearSlots[code] then
                if not part then return {ok=false,error='ambiguous_slot',slot=code} end
                local item=api.catalogue[part.hash]
                pieces[#pieces+1]={slot=code,hash=fmt(part.hash),variant=fmt(part.variant),
                    catalogueId=item and item.id,locked=BMConfig.removable[code]==nil}
            end
        end
        table.sort(pieces,function(a,b)return a.slot<b.slot end)
        return {ok=true,citizenId=citizen,pieces=pieces}
    end
    exports('GetEquippedSet',function()
        if busy then return {ok=false,error='busy'} end
        local citizen=api.session()
        if not citizen then return {ok=false,error='not_ready'} end
        if type(GetPlayerOutfit)~='function' then return {ok=false,error='unsupported'} end
        local state,why=snapshot()
        if not state then return {ok=false,error=why} end
        return result(citizen,state)
    end)

    -- Validate the entire ordered patch before sending any writes to the game.
    local function plan(rows,state,sex)
        if type(rows)~='table' or #rows==0 or #rows>32 then return nil,'invalid_set' end
        local list,seen={},{}
        for index,row in pairs(rows) do
            if type(index)~='number' or not math.tointeger(index) or index<1 or index>#rows
                or type(row)~='table' then return nil,'invalid_set' end
            local slot,hash,variant=hex(row.slot),hex(row.hash),hex(row.variant)
            if not slot or not hash or hash==0 or not variant or seen[slot] or state[slot]==false
                or (row.remove~=nil and type(row.remove)~='boolean') then return nil,'invalid_piece' end
            if not BMConfig.removable[fmt(slot)] or api.slot(hash)~=slot then return nil,'unsupported_slot' end
            local item=api.catalogue[hash]
            if not row.remove and item and item.sex~=0 and item.sex~=sex then return nil,'wrong_model' end
            if row.remove and state[slot] and not api.matches(state[slot],{hash=hash,variant=variant}) then
                return nil,'stale_piece'
            end
            seen[slot]=true
            list[index]={slot=slot,hash=hash,variant=variant,remove=row.remove==true}
        end
        for i=1,#rows do if not list[i] then return nil,'invalid_set' end end
        return list
    end

    local function satisfied(state,op)
        if op.remove then return state[op.slot]==nil end
        return api.matches(state[op.slot],op)
    end
    local function queue(citizen,rows,request)
        if BMConfig.clothingAfterEntry~='inventory' and BMConfig.clothingAfterEntry~='external' then
            return false,'creator_owned'
        end
        if busy then return false,'busy' end
        if type(request)~='string' or #request<1 or #request>64 then return false,'invalid_request' end
        if type(GetPlayerOutfit)~='function' or type(SetPlayerOutfitPiece)~='function' then return false,'unsupported' end
        local who,ticket,gen,sex=api.session()
        if not who or who~=citizen then return false,'not_ready' end
        local ped=PlayerPedId()
        if ped==0 or IsEntityDead(ped) then return false,'not_ready' end
        local model=GetEntityModel(ped)
        local initial,why=snapshot()
        if not initial then return false,why end
        local ops,problem=plan(rows,initial,sex)
        if not ops then return false,problem end
        local function current()
            local id,t,g=api.session()
            return id==who and t==ticket and g==gen and PlayerPedId()==ped and GetEntityModel(ped)==model
                and not IsEntityDead(ped)
        end
        local completed=0
        local function run()
            local limit=GetGameTimer()+30000
            for i,op in ipairs(ops) do
                local timeout=math.min(limit,GetGameTimer()+8500)
                local sent=false
                while true do
                    if not current() then return false,'character_changed' end
                    local state,err=snapshot()
                    if not state then return false,err end
                    if satisfied(state,op) then break end
                    if state[op.slot]==false then return false,'ambiguous_slot' end
                    if GetGameTimer()>=timeout then return false,'unverified' end
                    if not sent then
                        if op.remove and not api.matches(state[op.slot],op) then return false,'stale_piece' end
                        local accepted,reason=SetPlayerOutfitPiece(op.hash,op.variant,op.remove)
                        if not accepted and reason~='busy' then return false,'refused' end
                        sent=accepted
                    end
                    Wait(120)
                end
                completed=i
            end
            if not current() then return false,'character_changed' end
            local state,err=snapshot()
            if not state then return false,err end
            for slot in pairs(api.anatomy) do
                if not api.matches(state[slot],initial[slot]) then return false,'body_changed' end
            end
            for _,op in ipairs(ops) do if not satisfied(state,op) then return false,'displaced' end end
            return true
        end
        busy=true
        CreateThread(function()
            local ran,ok,err=pcall(run)
            busy=false
            if not ran then ok,err=false,'client_error' end
            TriggerEvent('bm_appearance:equipmentResult',request,citizen,ok,err or '',completed)
        end)
        return true
    end
    exports('ApplyEquippedSet',queue)
    exports('ApplyEquippedPiece',function(citizen,piece,request)
        return queue(citizen,{piece},request)
    end)
end
