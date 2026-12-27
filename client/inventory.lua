-- External visual equipment adapter. Ownership stays with the inventory server.
function BMConfig.installInventory(api)
    local pending
    local function code(v) return ('%08X'):format(v & 0xffffffff) end
    local function parse(v)
        if type(v)=='string' and #v==8 and v:match('^%x+$') then return tonumber(v,16) end
    end
    local function inspect()
        if not GetPlayerOutfitNow then return nil,'unsupported' end
        local list,reason=GetPlayerOutfitNow()
        if not list then return nil,reason or 'unavailable' end
        local slots=api.read(list)
        for k in pairs(api.anatomy) do if not slots[k] then return nil,'incomplete_body' end end
        return slots
    end
    exports('GetEquippedSet',function()
        if pending then return {ok=false,error='busy'} end
        local citizen=api.session()
        if not citizen then return {ok=false,error='not_ready'} end
        local equipped,reason=inspect()
        if not equipped then return {ok=false,error=reason} end
        local result={}
        for category,x in pairs(equipped) do
            local key=code(category)
            if BMConfig.removable[key] or BMConfig.underwearSlots[key] then
                if not x then return {ok=false,error='ambiguous_slot',slot=key} end
                result[#result+1]={slot=key,locked=not BMConfig.removable[key],hash=code(x.hash),
                    variant=code(x.variant),catalogueId=(api.catalogue[x.hash] or {}).id}
            end
        end
        table.sort(result,function(x,y)return x.slot<y.slot end)
        return {ok=true,citizenId=citizen,pieces=result}
    end)
    local function prepare(rows,sex)
        if type(rows)~='table' or #rows<1 or #rows>32 then return nil,'invalid_set' end
        local bySlot,count={},0
        for i,v in pairs(rows) do
            if type(i)~='number' or i%1~=0 or i<1 or i>#rows or type(v)~='table' then return nil,'invalid_set' end
            local c,h,variant=parse(v.slot),parse(v.hash),parse(v.variant)
            if not c or bySlot[c] or not h or h==0 or not variant or
                (v.remove~=nil and type(v.remove)~='boolean') then return nil,'invalid_piece' end
            if not BMConfig.removable[code(c)] or api.slot(h)~=c then return nil,'unsupported_slot' end
            local item=api.catalogue[h]
            if not v.remove and item and item.sex~=0 and item.sex~=sex then return nil,'wrong_model' end
            count=count+1
            bySlot[c]={hash=h,variant=variant,remove=v.remove==true,index=i}
        end
        if count~=#rows then return nil,'invalid_set' end
        return bySlot
    end
    local function submit(citizen,rows,key)
        if BMConfig.clothingAfterEntry~='external' and BMConfig.clothingAfterEntry~='inventory' then return false,'creator_owned' end
        if pending then return false,'busy' end
        if not GetPlayerOutfitNow or not SetPlayerOutfitPiece then return false,'unsupported' end
        if type(key)~='string' or #key==0 or #key>64 then return false,'invalid_request' end
        local who,ticket,generation,sex=api.session()
        local actor=PlayerPedId()
        if not who or who~=citizen or actor==0 or IsEntityDead(actor) then return false,'not_ready' end
        local model=GetEntityModel(actor)
        local changes,why=prepare(rows,sex)
        if not changes then return false,why end
        local function active()
            local current,token,epoch=api.session()
            return current==who and token==ticket and epoch==generation and PlayerPedId()==actor
                and not IsEntityDead(actor) and GetEntityModel(actor)==model
        end
        pending=key
        CreateThread(function()
            local ran,ok,reason=pcall(BMOutfit.equip,actor,model,changes,active,api.matches)
            pending=nil
            if not ran then ok,reason=false,'client_error' end
            TriggerEvent('bm_appearance:equipmentResult',key,who,ok,reason or '',ok and #rows or 0)
        end)
        return true
    end
    exports('ApplyEquippedSet',submit)
    exports('ApplyEquippedPiece',function(id,x,key)return submit(id,{x},key) end)
end
