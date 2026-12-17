local original, useOriginal
local function rememberPlayer(ped)
    if original or GetPlayerModelChangeState() ~= 0 or not IsPedHuman(ped) then return end
    local key = GetEntityModel(ped)
    if key ~= 0 then
        original = {model=string.format('0x%016X', key), group=IsPedMale(ped) and 'Men' or 'Women'}
    end
end
local sequence = 0
local pending
local opened = false
local inEntry = true
local heldPed
local camera, viewForward, viewPed
local placement
local staging = false
local orbit, framing, zoom, brightness = 0, 'body', 1, 2.4
local light, fillLight, currentLook
local frames = {
    body = {distance=3.35, height=0.0},
    legs = {distance=1.85,height=-0.43},
    feet = {distance=1.05,height=-0.78},
    upper = {distance=1.8, height=0.34},
    face = {distance=0.98, height=0.66}
}

local function hold(ped)
    if heldPed == ped then return end
    heldPed = ped
    if ped ~= 0 then
        FreezeEntityPosition(ped, true)
        SetEntityInvincible(ped, true)
    end
end

local function clearCamera()
    if not camera then return end
    RenderScriptCams(false, false, 0, true, false, 0)
    if DoesCamExist(camera) then DestroyCam(camera, false) end
    camera,viewForward,viewPed = nil,nil,nil
end

local function release()
    inEntry = false
    clearCamera()
    ClearFocus()
    local ped = PlayerPedId()
    if ped ~= 0 and DoesEntityExist(ped) then
        FreezeEntityPosition(ped, false)
        SetEntityInvincible(ped, false)
    end
end

local framePreview
local function entryLoop()
    while inEntry do
        local ped = PlayerPedId()
        if opened and ped ~= 0 and DoesEntityExist(ped) then hold(ped); rememberPlayer(ped) end
        if opened and camera and framePreview then framePreview(true) end
        if camera and light and brightness > 0 then
            DrawLightWithRange(light, 255, 245, 237, 5.5, brightness)
            if fillLight then DrawLightWithRange(fillLight, 218, 232, 255, 4.5, brightness*0.48) end
        end
        Wait(0)
    end
end
CreateThread(entryLoop)

local function leaveVehicle(ped)
    if not IsPedInAnyVehicle(ped, false, false, false) then return true end
    FreezeEntityPosition(ped, false)
    TaskLeaveAnyVehicle(ped, 0, 16)
    local deadline = GetGameTimer() + 3500
    while IsPedInAnyVehicle(ped, false, false, false) and GetGameTimer() < deadline do Wait(50) end
    if IsPedInAnyVehicle(ped, false, false, false) then ClearPedTasksImmediately(ped, false, false) end
    FreezeEntityPosition(ped, true)
    return not IsPedInAnyVehicle(ped, false, false, false)
end

local function place(ped, destination)
    local x, y = destination.x, destination.y
    local hint = destination.z or 35.0
    local at = vector3(x, y, hint)
    SetFocusPosAndVel(at, vector3(0.0, 0.0, 0.0))
    SetEntityCoordsNoOffset(ped, at, false, false, false, -1.0)
    local deadline = GetGameTimer() + 6500
    if destination.interior then
        SetEntityHeading(ped,destination.heading)
        repeat
            RequestCollisionAtCoord(at)
            Wait(100)
            if HasCollisionLoadedAroundEntity(ped) then ClearFocus() return true end
        until GetGameTimer() >= deadline
        ClearFocus()
        return false
    end
    repeat
        RequestCollisionAtCoord(at)
        local found, z = GetGroundZFor_3dCoord(x, y, hint + 35.0)
        if found and z > -50.0 and z < 600.0 then
            SetEntityCoordsNoOffset(ped, vector3(x, y, z + 0.99), false, false, false, -1.0)
            SetEntityHeading(ped, destination.heading)
            if HasCollisionLoadedAroundEntity(ped) then
                ClearFocus()
                return true
            end
        end
        Wait(50)
    until GetGameTimer() >= deadline
    ClearFocus()
    -- Only an explicitly configured height may be used as a fallback.
    if destination.z and HasCollisionLoadedAroundEntity(ped) then
        SetEntityCoordsNoOffset(ped, at, false, false, false, -1.0)
        SetEntityHeading(ped, destination.heading)
        return true
    end
    return false
end

-- VI:MP 0.3.2 reads the local outfit once a second. Never submit just the
-- changed item as the setter rebuilds the entire ped inventory.
local wardrobe, byHash = {}, {}
local changedAt

local hairSlot=0x864B03AE
local hatSlot=0x9925C067
local slots, originalParts, lastAttempt = {}, nil, nil
local anatomy = {[0x378AD10C]='Head',[0xEA24B45E]='Eyes',[0x3817131D]='Upper body',[0x44925BFD]='Lower body'}
-- JOAAT category names for diagnostics only. Keep the write guard separate.
local labels={
    [0x2B7F9BC8]='Skin tone',[0x435C1AA9]='Beard colour',[0x44D2709F]='Beard',
    [0x7C50AD43]='Brows',[0x83A664E7]='Lashes',
    [0x83BC550A]='Hair colour',[hairSlot]='Hair',[0x96EDAE5C]='Teeth',
    [0xBB5A1E47]='Lash colour',[0xBC5D1108]='Brow colour',
    [0xF87BA513]='Eye caps',[0xA228CC57]='Body hair'
}
local function slotOf(hash)
    if slots[hash] then return slots[hash] end
    if not Citizen or not Citizen.InvokeNative then return 0 end
    local ok,value=pcall(Citizen.InvokeNative,0xDD880D8F2B9452E2,hash)
    if ok and math.tointeger(value) then
        if value==0 then return 0 end
        slots[hash]=value & 0xffffffff
        return slots[hash]
    end
    return 0
end
for code,label in pairs(JDMEntry.removable) do
    local slot=tonumber(code,16)
    labels[slot]=label
end
local function reportParts()
    local lines,occupied,count,unknown={},{},0,0
    for _,it in ipairs(GetPlayerOutfit() or {}) do
        local s=slotOf(it.hash)
        if s~=0 and not occupied[s] then occupied[s]=true count=count+1 end
        local known=byHash[it.hash]
        local label=anatomy[s] or labels[s] or (known and known.group)
        if not label then unknown=unknown+1 end
        lines[#lines+1]=('%08X  %08X  %08X  %s'):format(s,it.hash,it.variant or 0,
            (label or 'Unknown')..(known and (' / '..known.label) or ''))
    end
    table.sort(lines)
    return ('%d occupied slots | %d items | %d unclassified\n'):format(count,#lines,unknown)..table.concat(lines,'\n')
end
local pieceWriter = type(SetPlayerOutfitPiece)=='function' and SetPlayerOutfitPiece or JdmLabPiece
local direct=type(pieceWriter)=='function'
local legacy=JDMEntry.allowLegacyReplacement and type(SetPlayerOutfitItem)=='function'
local function applyItem(hash,variant,remove)
    if direct then return pieceWriter(hash,variant,remove) end
    if legacy and not remove then return SetPlayerOutfitItem(hash,variant) end
    return false,'not available'
end
if type(GetPlayerOutfit)=='function' and (direct or legacy) then
    wardrobe = json.decode(LoadResourceFile(GetCurrentResourceName(),'ui/wardrobe.json') or '[]') or {}
    for _,item in ipairs(wardrobe) do byHash[tonumber(item.id,16)] = item end
end
local wardrobeError
if type(GetPlayerOutfit)~='function' then
    wardrobeError='This client cannot read outfits (GetPlayerOutfit unavailable).'
elseif not (direct or legacy) then
    wardrobeError='No clothing editor available. Check SetPlayerOutfitItem support and allowLegacyReplacement.'
elseif #wardrobe==0 then
    wardrobeError='Wardrobe catalogue empty. Check jdm_creator/ui/wardrobe.json.'
end
if wardrobeError then print('[jdm_creator] '..wardrobeError) end

-- Lab 2 Plus. Only send one item and an explicit mode to the patched client.
local bodyBaseline = {}
local originals, owner, ownerModel = {}, nil, nil
local function captureSlots()
    local result={}
    for _,part in ipairs(GetPlayerOutfit() or {}) do
        local category=slotOf(part.hash)
        if category~=0 then
            if result[category]~=nil then result[category]=false
            else result[category]={hash=part.hash,variant=part.variant or 0} end
        end
    end
    return result
end

local function pack(v)
    return v==0x44E21C90 and 0 or v
end
local function matches(a,b)
    if b and b.empty then return a==nil end
    return a and b and a.hash==b.hash and pack(a.variant)==pack(b.variant)
end

local outstanding, changes, omitted, hairHat = nil, nil, {}, nil
local function differences(before,after,category,targets)
    local blocked,other={},{}
    for slot,part in pairs(before) do
        local now=after[slot]
        if slot~=category and part and not matches(now,part) then
            local name=anatomy[slot] or labels[slot] or (byHash[part.hash] or {}).label
            -- An absent unrelated wearable is inconclusive. A different item or variant is evidence.
            local list=(anatomy[slot] or targets[slot] or now~=nil) and blocked or other
            local state=now==false and 'ambiguous' or not now and 'not reported' or
                ('%08X/%08X'):format(now.hash,now.variant)
            list[#list+1]=('%s [%08X] %08X/%08X -> %s'):format(name or 'Unknown',slot,part.hash,part.variant,state)
        end
    end
    table.sort(blocked)
    table.sort(other)
    return blocked,other
end

-- Only these native top slots have evidence of mutual displacement.
local pairedTop={[0x3F50F104]=0xB7174333,[0xB7174333]=0x3F50F104}
-- Wait for a previous request to finish, never retry an accepted write.
local function writePiece(ped,model,hash,variant,remove)
    local deadline=GetGameTimer()+8200
    repeat
        if PlayerPedId()~=ped or GetEntityModel(ped)~=model then return false,'model changed' end
        local ok,why=applyItem(hash,variant,remove)
        if ok or why~='busy' then return ok,why end
        Wait(80)
    until GetGameTimer()>=deadline
    return false,'busy'
end

local function dressPieces(ped,preset,wear)
    wear=wear or {}
    local model=tonumber(preset.model)
    if owner~=ped or ownerModel~=model then
        bodyBaseline={}
        originals,owner,ownerModel={},ped,model
        outstanding,changes,omitted=nil,nil,{}
        originalParts,lastAttempt=nil,nil
    end
    if not next(wear) and not next(originals) then return true end
    if #wardrobe==0 then
        return false,'Individual clothing is unavailable on this client. Choose the default outfit to enter.',true
    end
    if changedAt then
        Wait(math.max(0,changedAt+1800-GetGameTimer()))
        changedAt=nil
    end
    local function current()
        return PlayerPedId()==ped and GetEntityModel(ped)==model
    end
    if not current() then return false,'Character changed. Reopen the preview.' end
    local worn=captureSlots()
    -- A later partial read must never become the baseline for a subsequent edit.
    if next(wear) then
        for slot,name in pairs(anatomy) do
            if not worn[slot] or (bodyBaseline[slot] and not matches(worn[slot],bodyBaseline[slot])) then
                return false,'Cannot verify '..name..'. Wait and retry or switch presets.'
            end
        end
        for slot in pairs(anatomy) do bodyBaseline[slot]=worn[slot] end
    end
    for slot,part in pairs(omitted) do
        if matches(worn[slot],part) then
            omitted[slot]=nil
        elseif worn[slot]~=nil then
            return false,('Previously omitted slot %08X has changed. Switch presets.'):format(slot),true
        end
    end
    if omitted[hairSlot] and hairHat and worn[hatSlot]~=nil and not matches(hairHat,worn[hatSlot]) then
        return false,'Hat changed while hair was unverified. Switch presets.',true
    end
    if not next(omitted) and not outstanding then changes=nil end
    if outstanding then
        local blocked=differences(outstanding.before,worn,outstanding.category,outstanding.targets)
        if #blocked>0 and next(wear) then
            return false,'Still unverified: '..blocked[1]..'. Reset the outfit or switch preset.'
        end
        if #blocked==0 then outstanding,changes=nil,nil end
    end
    local plan,targets={},{}
    local function add(category,target,name,reset)
        if targets[category] then return false end
        targets[category]=target
        if not matches(worn[category],target) then
            plan[#plan+1]={category=category,target=target,name=name,reset=reset}
        end
        return true
    end
    local swap,baseline
    local oldTop=originals.top
    if direct and oldTop and pairedTop[oldTop.category] and not outstanding then
        local from=oldTop.category
        local to=pairedTop[from]
        baseline=oldTop.base
        local desired=type(wear.top)=='string' and byHash[tonumber(wear.top,16)]
        local destination=desired and slotOf(tonumber(desired.id,16)) or (not wear.top and baseline and baseline.category)
        if destination==to and baseline then
            local function owns(parts)
                for slot in pairs(anatomy) do
                    if not matches(parts[slot],bodyBaseline[slot]) then return false end
                end
                return parts[to]==nil and matches(parts[from],{hash=oldTop.added,variant=0x44E21C90})
            end
            if not owns(worn) or (omitted[to] and (baseline.category~=to or not matches(omitted[to],baseline.part))) then
                return false,'Top changed outside the preview. Switch presets before retrying.',true
            end
            swap={from=from,to=to,owns=owns}
        end
    end
    local resets={}
    for name,old in pairs(originals) do
        if not wear[name] then
            resets[name]=true
            if name=='top' and swap then
                add(swap.to,baseline.part,name,true)
            else
                add(old.category,old.part,name,true)
            end
        end
    end
    for name,id in pairs(wear) do
        local hash=type(id)=='string' and tonumber(id,16)
        local item=byHash[hash]
        if not item or item.slot~=name or (item.sex~=0 and item.sex~=(preset.group=='Men' and 1 or 2)) then
            return false,'Choose a piece for this model.',true
        end
        local category=slotOf(hash)
        local switching=name=='top' and swap and category==swap.to
        if category==0 or anatomy[category] or worn[category]==false or (omitted[category] and not switching) or (not direct and not worn[category]) then
            return false,item.label..' has an ambiguous or unverified slot. Try another piece or preset.',true
        end
        if originals[name] and originals[name].category~=category and not switching then
            return false,'Reset the previous piece before switching clothing types.',true
        end
        if not add(category,{hash=hash,variant=0x44E21C90},name,false) then
            return false,'These pieces use the same game slot. Remove one in Wearing first.',true
        end
    end
    if swap and targets[swap.from] then return false,'Another piece occupies the previous top slot.',true end
    for _,edit in ipairs(plan) do
        if omitted[hairSlot] and edit.category==hatSlot then
            return false,'Hair is unverified under this hat. Switch presets before changing hats.',true
        end
        if worn[edit.category]==false or (edit.reset and not worn[edit.category] and not (swap and edit.name=='top')) then return false,'Original slot unavailable. Switch presets.',true end
    end
    -- Replay saved layers from inside out, with removals in reverse order.
    local order={top=1,Shirts=2,Sweatshirts=3,Hoodies=4,Vests=5,outer=6}
    table.sort(plan,function(a,b)
        if swap and (a.name=='top' or b.name=='top') then return b.name=='top' and a.name~='top' end
        if a.reset~=b.reset then return a.reset end
        local x,y=order[a.name] or 7,order[b.name] or 7
        if x~=y then
            if a.reset then return x>y end
            return x<y
        end
        return a.name<b.name
    end)
    local function failed(message)
        lastAttempt=reportParts()
        return false,message..' Check the preview or reset the outfit.'
    end
    local notes={}
    -- A zipped garment can knock out the selected inner piece (or vice versa).
    -- Give the missing layer one reverse-order attempt, only on an unchanged body.
    local repairUsed=false
    local function recoverLayer(after,expected)
        if not direct or repairUsed or not current() then return after end
        local present,missing
        for slot,target in pairs(targets) do
            local item=target.hash and byHash[target.hash]
            if item and item.layer then
                if matches(after[slot],target) then present=slot
                elseif after[slot]==nil then missing=slot end
            end
        end
        if not present or not missing or not expected[missing] or
            not matches(expected[missing],targets[missing]) then return after end
        for slot,part in pairs(bodyBaseline) do
            if not matches(after[slot],part) then return after end
        end
        local blocked=differences(expected,after,missing,targets)
        if #blocked>0 then return after end
        repairUsed=true
        local piece=targets[missing]
        if not writePiece(ped,model,piece.hash,piece.variant,false) then
            lastAttempt=nil
            return nil,'The game refused the missing layer. Try another combination.'
        end
        local deadline=GetGameTimer()+9500
        repeat
            Wait(120)
            if not current() then return after end
            after=captureSlots()
            if matches(after[missing],piece) then break end
        until GetGameTimer()>deadline
        for slot,part in pairs(bodyBaseline) do
            if not matches(after[slot],part) then return after end
        end
        if (matches(after[missing],piece) and after[present]==nil) or
           (after[missing]==nil and matches(after[present],targets[present])) then
            lastAttempt=nil
            return nil,'These two garments cannot stay on together. Try another combination.'
        end
        return after
    end
    -- Fast path: send every piece back to back (the writer says 'busy' until the last one is on),
    -- then read once. Whatever did not take is done one by one below.
    local rest,sent=plan,{}
    if direct and #plan>1 and not swap then
        local before=captureSlots()
        for slot,part in pairs(omitted) do before[slot]=part end
        for _,edit in ipairs(plan) do
            local category=edit.category
            if (before[category] or worn[category]) and not matches(before[category],worn[category]) then return failed('The worn item changed.') end
        end
        originalParts=originalParts or reportParts()
        for i,edit in ipairs(plan) do
            if not current() then return false,'Character changed during the outfit update.' end
            local category,target=edit.category,edit.target
            local piece=target.empty and before[category] or target
            if target.empty and (not piece or piece.hash~=originals[edit.name].added) then break end
            if inEntry then SendNUIMessage({type='jdmWearProgress',index=i,total=#plan,slot=edit.name}) end
            local deadline=GetGameTimer()+5000
            local ok,why
            repeat
                ok,why=applyItem(piece.hash,piece.variant,target.empty==true)
                if ok or why~='busy' then break end
                Wait(0)
                if not current() then return false,'Character changed during the outfit update.' end
            until GetGameTimer()>deadline
            if not ok then break end
            originals[edit.name]=originals[edit.name] or {category=category,part=before[category] or {empty=true}}
            if not edit.reset then originals[edit.name].added=target.hash end
            sent[category]=target
        end
        if next(sent) then
            local expected={}
            for slot,part in pairs(before) do
                if not sent[slot] then expected[slot]=part end
            end
            local deadline=GetGameTimer()+4000
            local after,done,blocked,other
            repeat
                Wait(100)
                if not current() then return false,'Character changed during the outfit update.' end
                after=captureSlots()
                done=true
                for slot,target in pairs(sent) do
                    if not matches(after[slot],target) then done=false end
                end
                blocked,other=differences(expected,after,nil,targets)
            until (done and #blocked==0) or GetGameTimer()>deadline
            if #blocked>0 then
                local reason
                after,reason=recoverLayer(after,expected)
                if not after then return false,reason,false,true end
                blocked,other=differences(expected,after,nil,targets)
            end
            if #blocked>0 then
                for slot,target in pairs(sent) do
                    if not target.empty then expected[slot]=target end
                end
                outstanding=outstanding or {before=expected,targets=targets}
                changes=table.concat(blocked,'\n')..'\n'..table.concat(other,'\n')
                return failed('Outfit applied. Could not verify '..blocked[1]..'.')
            end
            omitted={}
            for slot,part in pairs(expected) do
                if part and after[slot]==nil then omitted[slot]=part end
            end
            hairHat=omitted[hairSlot] and before[hatSlot] or nil
            notes=other
            rest={}
            for _,edit in ipairs(plan) do
                if not matches(after[edit.category],edit.target) then rest[#rest+1]=edit end
            end
        end
    end
    for i,edit in ipairs(rest) do
        if not current() then return false,'Character changed during the outfit update.' end
        local category,target=edit.category,edit.target
        local before=captureSlots()
        local switching=swap and edit.name=='top'
        if switching and not swap.owns(before) then return failed('Top changed before the swap.') end
        for slot,part in pairs(omitted) do
            if not switching or slot~=category then before[slot]=part end
        end
        if (before[category] or worn[category]) and not matches(before[category],worn[category]) then return failed('The worn item changed.') end
        originalParts=originalParts or reportParts()
        if inEntry then SendNUIMessage({type='jdmWearProgress',index=i,total=#rest,slot=edit.name}) end
        local piece=target.empty and before[category] or target
        if target.empty and (not piece or piece.hash~=originals[edit.name].added) then
            return failed('The added piece changed. Removal cancelled.')
        end
        local ok,why=writePiece(ped,model,piece.hash,piece.variant,target.empty==true)
        if not ok then
            local msg=why=='disabled' and 'Enable outfit_edit=1 and outfit_piece=1 in vimp.ini and restart the game.'
                or 'Cannot change '..edit.name..' ('..tostring(why)..').'
            if i==1 and not next(sent) then return false,msg,true end
            return failed(msg)
        end
        originals[edit.name]=originals[edit.name] or {category=category,part=before[category] or {empty=true}}
        if not edit.reset and not switching then originals[edit.name].added=target.hash end
        -- A swap only adds the requested piece. Never strip the other slot manually.
        if swap then
            if switching then before[swap.from]=nil end
            -- An unrelated edit runs before the swap. Do not verify a future
            -- target against a previously displaced tank or tee.
            if not switching and omitted[swap.to] then before[swap.to]=nil end
        end
        -- The client re-reads the outfit once a second: move on as soon as a read shows the piece and
        -- nothing else changed. Anything odd gets two more reads before it is judged.
        local deadline=GetGameTimer()+11000
        local seenAt,after,blocked,other
        repeat
            Wait(100)
            if not current() then return false,'Character changed during the outfit update.' end
            after=captureSlots()
            if matches(after[category],target) and (not switching or after[swap.from]==nil) then
                seenAt=seenAt or GetGameTimer()
                blocked,other=differences(before,after,category,targets)
                local clean=#blocked==0
                for slot,part in pairs(before) do
                    if slot~=category and part and not omitted[slot] and not matches(after[slot],part) then clean=false end
                end
                if clean or (#blocked==0 and GetGameTimer()-seenAt>=2200) then break end
                if #blocked>0 and not edit.reset and not repairUsed and GetGameTimer()-seenAt>=2200 then
                    local expected={}
                    for slot,part in pairs(before) do if slot~=category then expected[slot]=part end end
                    local reason
                    after,reason=recoverLayer(after,expected)
                    if not after then return false,reason,false,true end
                    if repairUsed then deadline=GetGameTimer()+2300 end
                end
            else seenAt=nil
            end
        until GetGameTimer()>deadline
        if not matches(after[category],target) then return failed('Could not verify '..edit.name..'.') end
        if switching and after[swap.from]~=nil then return failed('Both top slots are still occupied. Switch presets.') end
        -- Only the requested slot, other selected pieces and anatomy must be present.
        if #blocked>0 then
            outstanding=outstanding or {before=before,category=category,targets=targets}
            changes=table.concat(blocked,'\n')..'\n'..table.concat(other,'\n')
            return failed(edit.name..' applied. Could not verify '..blocked[1]..'.')
        end
        omitted={}
        for slot,part in pairs(before) do
            if slot~=category and part and after[slot]==nil then omitted[slot]=part end
        end
        hairHat=omitted[hairSlot] and before[hatSlot] or nil
        notes=other
    end
    -- One later read for the whole outfit instead of a long pause after every piece.
    if #plan>0 then
        Wait(1100)
        if not current() then return false,'Character changed during the outfit update.' end
        local final=captureSlots()
        for slot,target in pairs(targets) do
            if not matches(final[slot],target) then return failed('The outfit did not stay on.') end
        end
        if swap and final[swap.from]~=nil then return failed('Previous top returned. Switch presets.') end
        for slot,part in pairs(bodyBaseline) do
            if not matches(final[slot],part) then return failed('The body changed.') end
        end
        if swap and wear.top then
            originals.top={category=swap.to,added=targets[swap.to].hash,base=baseline,
                part=baseline.category==swap.to and baseline.part or {empty=true}}
        elseif not oldTop and direct and wear.top and originals.top then
            local top=originals.top
            local other=pairedTop[top.category]
            if other and matches(final[top.category],targets[top.category]) and final[other]==nil then
                if worn[other] and not worn[top.category] and matches(omitted[other],worn[other]) then
                    top.base={category=other,part=worn[other]}
                elseif worn[top.category] and worn[other]==nil and not omitted[other] then
                    top.base={category=top.category,part=worn[top.category]}
                end
            end
        end
    end
    if outstanding then
        local expected={}
        for slot,part in pairs(outstanding.before) do expected[slot]=part end
        for slot,part in pairs(targets) do expected[slot]=part end
        local blocked=differences(expected,captureSlots(),outstanding.category,outstanding.targets)
        if #blocked>0 then return failed('Still unverified: '..blocked[1]..'. Switch presets.') end
        outstanding=nil
    end
    for name in pairs(resets) do originals[name]=nil end
    lastAttempt=nil
    if #plan>0 then changes=#notes>0 and table.concat(notes,'\n') or nil end
    if changes then return true,'Applied. Check preview. Unreported unrelated items are listed in Part IDs.' end
    return true
end

-- Keep the model's original hash and variant in this client session only.
-- A saved outfit specifies which wardrobe slots to leave empty on its ped.
local hiddenLayers={}
local function layerKey(slot) return ('off:%08X'):format(slot) end

local function wearingNow()
    if type(GetPlayerOutfit)~='function' then return {} end
    local list,counts={},{}
    for _,part in ipairs(GetPlayerOutfit() or {}) do
        local slot=slotOf(part.hash)
        local code=('%08X'):format(slot)
        local kind=JDMEntry.removable[code]
        local known=byHash[part.hash]
        local id=('%08X'):format(part.hash)
        counts[slot]=(counts[slot] or 0)+1
        if kind or (not anatomy[slot] and not labels[slot]) then
            list[#list+1]={slot=code,id=id,kind=kind,label=known and known.label,
                removable=direct and kind~=nil and not omitted[slot] and not outstanding}
        end
    end
    for _,row in ipairs(list) do
        if counts[tonumber(row.slot,16)]~=1 then row.removable=false end
    end
    return list
end

local function changeLayer(ped,model,slot,part,remove)
    local function current() return PlayerPedId()==ped and GetEntityModel(ped)==model end
    local before=captureSlots()
    if not current() or not direct or not JDMEntry.removable[('%08X'):format(slot)]
        or anatomy[slot] or omitted[slot] or outstanding or slotOf(part.hash)~=slot then
        return false,'This layer cannot be changed safely.'
    end
    if remove and not matches(before[slot],part) or not remove and before[slot]~=nil then
        return false,'The layer changed. Refresh Wearing and retry.'
    end
    for category,name in pairs(anatomy) do
        if not before[category] or (bodyBaseline[category] and not matches(before[category],bodyBaseline[category])) then
            return false,'Cannot verify '..name..'. Wait for the model to load.'
        end
    end
    originalParts=originalParts or reportParts()
    local ok,reason=writePiece(ped,model,part.hash,part.variant,remove)
    if not ok then return false,'Cannot change this layer ('..tostring(reason)..').' end
    local untilTime=GetGameTimer()+(remove and 4200 or 10500)
    local stable
    repeat
        Wait(120)
        if not current() then return false,'Model changed during outfit edit.' end
        local after=captureSlots()
        local reached=remove and after[slot]==nil or not remove and matches(after[slot],part)
        if reached then
            if remove then hiddenLayers[slot]=part else hiddenLayers[slot]=nil end
            local blocked,other=differences(before,after,slot,{})
            if #blocked==0 and #other==0 then
                stable=stable or GetGameTimer()
                if GetGameTimer()-stable>=1100 then return true end
            else stable=nil end
        else stable=nil end
    until GetGameTimer()>untilTime
    -- Do not commit a removal that changed another slot. Attempt a guarded restore.
    if remove and current() and captureSlots()[slot]==nil then
        if writePiece(ped,model,part.hash,part.variant,false) then
            local deadline=GetGameTimer()+9500
            repeat
                Wait(120)
                if not current() then break end
                local now=captureSlots()
                if matches(now[slot],part) then
                    hiddenLayers[slot]=nil
                    local blocked,other=differences(before,now,nil,{})
                    if #blocked==0 and #other==0 then return false,'This also affected another layer. Original restored.' end
                end
            until GetGameTimer()>deadline
        end
    end
    lastAttempt=reportParts()
    return false,'Could not verify the outfit. Reset or switch presets before saving.'
end

-- Only retire a garment from the same layer. Keep the other layer selected.
local nativeLayer={
    [0xB7174333]='Base',[0x3F50F104]='Base',[0x1B3E549C]='Base',
    [0xB82D0DBA]='Outer',[0x70D4BE6A]='Outer',[0x690FFEE0]='Outer',
    [0xE06D30CE]='Outer',[0x485EE834]='Outer',[0xAC641C9A]='Outer'
}
local function prepareLayers(ped,model,pieces,off)
    local desired={}
    for name,id in pairs(pieces) do
        local hash=type(id)=='string' and tonumber(id,16)
        local item=hash and byHash[hash]
        if item and item.layer then
            local slot=slotOf(hash)
            if slot==0 or anatomy[slot] or item.slot~=name or desired[item.layer] then
                return false,'Choose one valid garment per layer.'
            end
            desired[item.layer]=slot
        end
    end
    if not next(desired) or not direct then return true,nil,false end
    if changedAt then Wait(math.max(0,changedAt+1800-GetGameTimer())) changedAt=nil end
    local samePed=owner==ped and ownerModel==model
    local snapshot=captureSlots()
    local touched=false
    for slot,layer in pairs(nativeLayer) do
        local destination=desired[layer]
        -- Only use the displacement path if a verified baseline exists.
        local paired=destination and pairedTop[slot]==destination
        local previousTop=originals.top
        local tracked=paired and previousTop and previousTop.category==slot and previousTop.base
        if paired and hiddenLayers[slot] then off[slot]=true end
        if (destination and destination~=slot and (not paired or
            (previousTop and previousTop.category==slot and not tracked)))
            or (not destination and off[slot]) then
            off[slot]=true
            local part=snapshot[slot]
            if part==false then return false,'Duplicate garments in the '..layer..' layer.' end
            local previous,record
            if samePed then
                for key,old in pairs(originals) do
                    if old.category==slot then previous,record=key,old break end
                end
            end
            if part then
                if record and part.hash~=record.added then return false,'The worn layer changed. Refresh Wearing.' end
                local ok,reason=changeLayer(ped,model,slot,part,true)
                if not ok then return false,reason end
                touched=true
            end
            if record then
                -- Preserve only the preset piece for Reset, never the outgoing selection.
                hiddenLayers[slot]=nil
                if record.base then
                    hiddenLayers[record.base.category]=record.base.part
                    if matches(omitted[record.base.category],record.base.part) then omitted[record.base.category]=nil end
                elseif not record.part.empty then hiddenLayers[slot]=record.part end
                originals[previous]=nil
            end
        end
    end
    return true,nil,touched
end

local function dress(ped,preset,wear)
    local model=tonumber(preset.model)
    if owner~=ped or ownerModel~=model then
        hiddenLayers={}
        dressPieces(ped,preset,{})
    end
    local pieces,off={},{}
    for key,id in pairs(wear or {}) do
        local slot=JDMEntry.removalSlot(key)
        if slot and id=='off' then off[slot]=true else pieces[key]=id end
    end
    local ready,problem,touched=prepareLayers(ped,model,pieces,off)
    if not ready then return false,problem end
    -- Selecting a replacement turns its native slot back on.
    local replacements={}
    for name,id in pairs(pieces) do
        local hash=type(id)=='string' and tonumber(id,16)
        if hash and byHash[hash] then
            local slot=slotOf(hash)
            if off[slot] then off[slot]=nil wear[layerKey(slot)]=nil end
            -- Keep the exact preset variant for Reset, without flashing it on screen.
            if hiddenLayers[slot] and direct and (not originals[name] or (name=='top' and pairedTop[slot]==originals[name].category)) and not omitted[slot]
                and not outstanding and captureSlots()[slot]==nil then
                replacements[slot]={name=name,part=hiddenLayers[slot]}
            end
        end
    end
    local function progress(slot,index,total,verb)
        if inEntry and type(SendNUIMessage)=='function' then
            SendNUIMessage({type='jdmWearProgress',index=index,total=total,verb=verb,
                slot=JDMEntry.removable[('%08X'):format(slot)]})
        end
    end
    local restoring,restored=0,0
    for slot in pairs(hiddenLayers) do if not off[slot] and not replacements[slot] then restoring=restoring+1 end end
    for slot,part in pairs(hiddenLayers) do
        if not off[slot] and not replacements[slot] then
            restored=restored+1
            progress(slot,restored,restoring,'Restoring')
            local now=captureSlots()[slot]
            if matches(now,part) then hiddenLayers[slot]=nil
            else
                local ok,why=changeLayer(ped,model,slot,part,false)
                if not ok then return false,why end
                touched=true
            end
        end
    end
    local ok,why,unchanged,conflict=dressPieces(ped,preset,pieces)
    for slot,replacement in pairs(replacements) do
        local record=originals[replacement.name]
        if record and record.category==slot and record.part.empty then
            record.part=replacement.part
            if replacement.name=='top' and pairedTop[slot] then
                record.base={category=slot,part=replacement.part}
            end
            hiddenLayers[slot]=nil
        end
    end
    if not ok then
        if conflict then
            local layers={Base={},Outer={}}
            for slot,layer in pairs(nativeLayer) do layers[layer][layerKey(slot)]='off' end
            return false,why,false,layers
        end
        return false,why,unchanged and not touched
    end
    if next(off) then
        if not direct then return false,'Removing default layers requires individual clothing support.' end
        if changedAt then Wait(math.max(0,changedAt+1800-GetGameTimer())) changedAt=nil end
        local present=captureSlots()
        for slot in pairs(anatomy) do
            if not present[slot] then return false,'Wait for the full outfit to load.' end
        end
        local removing,removed=0,0
        for slot in pairs(off) do if present[slot] then removing=removing+1 end end
        for slot in pairs(off) do
            local part=present[slot]
            if part==false then return false,'Duplicate layers cannot be removed safely.' end
            if part then
                removed=removed+1
                progress(slot,removed,removing,'Removing')
                local changed,reason=changeLayer(ped,model,slot,part,true)
                if not changed then return false,reason end
            end
        end
        local final=captureSlots()
        for slot in pairs(off) do
            if final[slot]~=nil then return false,'An outfit layer returned. Retry or reset.' end
        end
    end
    return true,why
end

local function applyPed(preset)
    local ped = PlayerPedId()
    local deadline = GetGameTimer() + 7500
    while (ped == 0 or not DoesEntityExist(ped)) and GetGameTimer() < deadline do
        Wait(50)
        ped = PlayerPedId()
    end
    if ped == 0 or not DoesEntityExist(ped) then return nil, 'The game world is still loading. Try again.' end
    if inEntry then rememberPlayer(ped) end
    if inEntry and not leaveVehicle(ped) then return nil, 'The game could not move you out of the vehicle. Try again.' end
    if not IsModelAPed(preset.model) then return nil, 'This preset is unavailable in your game build.' end
    local model = tonumber(preset.model)
    if GetEntityModel(ped) ~= model then
        if not inEntry and IsPedInAnyVehicle(ped, false, false, false) then
            return nil, 'Leave your vehicle before reloading a different model.'
        end
        if not SetPlayerModel(PlayerId(), preset.model) then
            return nil, 'The game is still changing your model. Try again.'
        end
        originals,owner,ownerModel={},nil,nil
        originalParts,lastAttempt=nil,nil
        deadline = GetGameTimer() + 12000
        while GetPlayerModelChangeState() == 1 and GetGameTimer() < deadline do Wait(50) end
        ped = PlayerPedId()
        if GetPlayerModelChangeState() ~= 2 or ped == 0 or GetEntityModel(ped) ~= model then
            return nil, 'The game could not apply this preset. Try another appearance.'
        end
        changedAt=GetGameTimer()
    end
    if inEntry then hold(ped) end
    return ped
end

framePreview=function(refresh)
    local ped = PlayerPedId()
    if ped == 0 or not DoesEntityExist(ped) then return false end
    if not camera or not DoesCamExist(camera) then
        refresh=false
        local created = CreateCamera('DEFAULT_SCRIPTED_CAMERA', false)
        if not created or created == 0 or not DoesCamExist(created) then return false end
        camera = created
    end
    if refresh and viewForward and viewPed==ped and IsCamActive(camera) then
        RenderScriptCams(true,false,0,true,false,0)
        return true
    end
    if not viewForward or viewPed~=ped then
        viewForward,viewPed=GetEntityForwardVector(ped),ped
    end
    local at, forward = GetEntityCoords(ped, false),viewForward
    local angle = math.rad(orbit)
    local x = forward.x * math.cos(angle) - forward.y * math.sin(angle)
    local y = forward.x * math.sin(angle) + forward.y * math.cos(angle)
    local frame = frames[framing]
    local distance, height = frame.distance / zoom, frame.height
    light = vector3(at.x + x*1.45 - y*0.35, at.y + y*1.45 + x*0.35, at.z+1.1)
    fillLight = vector3(at.x+x*0.9+y*0.85, at.y+y*0.9-x*0.85, at.z+height-0.15)
    SetCamCoord(camera, at.x + x * distance, at.y + y * distance, at.z + height + 0.05, false)
    SetCamFov(camera, 42.0)
    local shift = distance * 0.235
    PointCamAtCoord(camera, at.x + y * shift, at.y - x * shift, at.z + height)
    if not refresh or not IsCamActive(camera) then
        SetCamActive(camera, true)
    end
    RenderScriptCams(true, false, 0, true, false, 0)
    return true
end

local function focus(value)
    opened = value
    SetNuiFocus(value, value)
end

-- Wait for the stock join overlay to finish before taking control of the player.
local lastCount, lastChange, stableAt, lastPed, loadingSince, lastLog
local requestedClose = false
local function selectorReady()
    local now = GetGameTimer()
    local count = GetNumResources()
    local ped = PlayerPedId()
    local valid = ped ~= 0 and DoesEntityExist(ped)
    local collision = valid and HasCollisionLoadedAroundEntity(ped)
    local loading, faded = GetIsLoadingScreenActive(), IsScreenFadedIn()
    if count ~= lastCount then
        lastCount, lastChange, stableAt = count, now, nil
    end
    local settled = count > 0 and now - lastChange >= 750
    if not settled or not collision or lastPed ~= ped then
        stableAt, loadingSince = nil, nil
    end
    lastPed = ped
    if settled and collision and not loading and faded then
        stableAt = stableAt or now
        if now - stableAt >= 1200 then
            print('[jdm_creator] World ready, opening character selection')
            return true
        end
    else
        stableAt = nil
    end
    if settled and collision and loading then
        loadingSince = loadingSince or now
        if not requestedClose and now - loadingSince >= 20000 then
            requestedClose = true
            print('[jdm_creator] Initial collision ready but loading screen still active, requesting close once')
            ShutdownLoadingScreen()
        end
    else
        loadingSince = nil
    end
    if not lastLog or now - lastLog >= 10000 then
        lastLog = now
        print(('[jdm_creator] Waiting for world resources=%d ped=%s collision=%s loading=%s fadedIn=%s'):format(
            count,tostring(valid),tostring(collision),tostring(loading),tostring(faded)))
    end
    return false
end

-- Two incompatible draft APIs. Control order and paired IDs follow VI-MP
-- #184 (T0YY). #233 exposes offsets keyed by hex ID and a separate scale.
-- Body-control research by KLVS and Z-ROX. Control names by SixNG.
local bodyReady,bodyMode=false,nil
local axes={
    {'fbc18785','47164eb7'},{'f8ca1901'},{'377b0101','48f90678'},{'f9bc636e','12b6dd5f'},
    {'b3e7142f','36c800c8'},{'8a7d0c78','b2efcb7f'},{'f9dc7b4c','c7717edf'},{'a064c82b','9b89a2b0'},
    {'efc858c0','74a5940e'},{'860a629a'},{'a1aede2a'},{'b0c81e7f','9ffec641'},
    {'3f088cd7'},{'0978bf99','596b89f1'},{'fc1aaed3'},{'6c83d62b'},
    {'a64a2b22','ee16a69c'},{'b65f7951','1d70bfc2'},{'2267feeb'},{'5a502ae2'},
    {'525a6395','7636ca63'},{'9e37dc2e'},{'4c92b04a','b3925c52'},{'798aa11f'},
    {'6d8264ca','fb039566'},{'ab82da7b'},{'c8a41369','5a7029e5'},{'37657a6b'},
    {'c0fd5915'},{'a981e727'},{'7e5f130b','49c5ac98'},{'33c4e1ea'},
    {'722b3991','e79422cf'},{'083e8443'},{'334633c1','efc4dbff'},{'97d111cf'}
}
local function applyShape(ped,values)
    if bodyMode=='array' then
        if not values or not values[37] then return SetPedBodyShape(ped,{}) end
        local data={table.unpack(values,1,37)}
        data[37]=math.max(100,data[37])
        return SetPedBodyShape(ped,data)
    end
    if bodyMode~='offsets' then return false end
    if not values or not values[37] then return ResetPedBody(ped) end
    local controls=GetPedBodyControls(ped)
    if not controls then return false end
    local has,offsets,available={},{},{}
    for _,control in ipairs(controls) do has[control.id]=true end
    for i,pair in ipairs(axes) do
        local positive,negative=pair[1],pair[2]
        available[i]=has[positive] or false
        local v=values[i]/100
        if available[i] and v~=0 then
            if v<0 and has[negative] then offsets[negative]=-v
            else offsets[positive]=v end
        end
    end
    if not SetPedBodyShape(ped,offsets) then return false end
    return SetPedBodyScale(ped,math.min(115,values[37])/100),available
end
local function shape(ped,values)
    if not ped or ped==0 or not DoesEntityExist(ped) then return false end
    local ok,result,available=pcall(applyShape,ped,values)
    return ok and result==true,ok and available or nil
end
local function probeBody()
    bodyMode=nil
    if type(SetPedBodyShape)~='function' then return false end
    if type(GetPedBodyControls)=='function' and type(SetPedBodyScale)=='function' and type(ResetPedBody)=='function' then
        bodyMode='offsets'
        local ok,controls=pcall(GetPedBodyControls,PlayerPedId())
        return ok and type(controls)=='table'
    end
    if type(SupportsBodyShape)~='function' then return false end
    bodyMode='array'
    local ok,present=pcall(SupportsBodyShape)
    return ok and present and shape(PlayerPedId(),{})
end

local remoteBodies={}
local function clearCopies()
    for _,copy in pairs(remoteBodies) do
        if copy.ped then shape(copy.ped,{}) end
    end
    remoteBodies={}
end
RegisterNetEvent('jdm_creator:body',function(id,values)
    if not bodyReady or id==GetPlayerServerId(PlayerId()) then return end
    local old=remoteBodies[id]
    if old and old.ped then shape(old.ped,{}) end
    remoteBodies[id]=type(values)=='table' and {values=values} or nil
end)
CreateThread(function()
    while true do
        Wait(1000)
        if bodyReady and not inEntry then
            for id,copy in pairs(remoteBodies) do
                local player=GetPlayerFromServerId(id)
                local ped=player~=-1 and GetPlayerPed(player) or 0
                local model=ped~=0 and DoesEntityExist(ped) and GetEntityModel(ped)
                if not model then copy.ped=nil
                elseif copy.ped~=ped or copy.model~=model then
                    if shape(ped,copy.values) then copy.ped,copy.model=ped,model end
                end
            end
        end
    end
end)

-- Local annotations only. No outfit writes, permission changes or server events.
local wardrobeBuild = '1.0.2.1' -- Custom loader target. Change when testing another build.
local noteKey = 'wardrobe:review:v1:'..wardrobeBuild
local starKey = 'wardrobe:stars:v1'
local ratings = {fits=true, missing=true, clips=true, unsure=true}
local function readNotes(key)
    local ok, value = pcall(function() return json.decode(GetResourceKvpString(key) or '{}') end)
    if ok and type(value)=='table' then return value end
    return {}
end
RegisterNUICallback('wardrobeNotes', function(data, reply)
    if not inEntry or type(data)~='table' then return reply({ok=false}) end
    if data.op=='read' then
        return reply({ok=true,build=wardrobeBuild,stars=readNotes(starKey),reviews=readNotes(noteKey)})
    end
    local id=data.id
    local item=type(id)=='string' and #id==8 and byHash[tonumber(id,16)]
    if not item or item.id~=id then return reply({ok=false}) end
    local key,field,value
    if data.op=='star' and type(data.value)=='boolean' then
        key,field,value=starKey,id,data.value or nil
    elseif data.op=='rate' and (ratings[data.value] or data.value=='clear') then
        local preset=JDMEntry.find(JDMEntry.presets,data.preset)
        if not preset then return reply({ok=false}) end
        local sex=preset.group=='Men' and 1 or 2
        if item.sex~=0 and item.sex~=sex then return reply({ok=false}) end
        -- All editor pieces currently use the default variant (0x44E21C90).
        key,field=noteKey,sex..':'..id..':0'
        if data.value~='clear' then value={rating=data.value,preset=preset.id} end
    else
        return reply({ok=false})
    end
    local notes=readNotes(key)
    notes[field]=value
    local encoded=json.encode(notes)
    SetResourceKvp(key,encoded)
    reply({ok=GetResourceKvpString(key)==encoded})
end)

-- Query metadata only. Never stream the whole list into the world.
local scanning, scanned = false, false
local function catalogueReady()
    if scanned then return true end
    if not scanning then
        scanning = true
        CreateThread(function()
            for index, preset in ipairs(JDMEntry.presets) do
                if preset.code then
                    local ok, valid = pcall(IsModelAPed, preset.model)
                    if not ok or not valid then preset.unavailable = true end
                end
                if index % 80 == 0 then Wait(0) end
            end
            scanned = true
        end)
    end
    return false
end

RegisterNUICallback('characterInterface', function(data, reply)
    if type(data) ~= 'table' or data.version ~= 2 then return reply({ok = false}) end
    if not inEntry then return reply({ok = true, entered = true}) end
    if not opened and not selectorReady() then return reply({ok=true, waiting=true}) end
    if not catalogueReady() then return reply({ok=true, waiting=true}) end
    focus(true)
    local ped = PlayerPedId()
    if ped ~= 0 and DoesEntityExist(ped) then rememberPlayer(ped) end
    bodyReady=probeBody()
    reply({ok = true, notesEnabled=type(GetResourceKvpString)=='function' and type(SetResourceKvp)=='function', bodyReady=bodyReady, bodyMode=bodyMode, faceLab=JDMEntry.faceLab and bodyReady and bodyMode=='offsets', wardrobe=wardrobe, wardrobeError=wardrobeError, presets = JDMEntry.presets, spawns = JDMEntry.spawns, originalGroup = original and original.group})
end)

-- Private lab. Only IDs enumerated on the current local ped are accepted.
local lab,labSerial=nil,0
local function labRequest(data)
    if not JDMEntry.faceLab or not bodyReady or bodyMode~='offsets' or type(GetPedBodyShape)~='function' then
        return {ok=false,error='Requires the Creator Lab body client.'}
    end
    local ped=PlayerPedId()
    local model=('%016X'):format(GetEntityModel(ped))
    if lab and (lab.ped~=ped or lab.model~=model) then lab=nil end
    if data.op=='scan' then
        if lab and not SetPedBodyShape(ped,lab.base) then return {ok=false,error='Cannot restore previous session.'} end
        local controls,why=GetPedBodyControls(ped)
        if not controls then return {ok=false,error=why or 'Ped not ready.'} end
        local known,rows,ids={},{},{}
        for i,pair in ipairs(axes) do
            for j,id in ipairs(pair) do known[id]={index=i,side=j} end
        end
        local prefix='face_lab_v1_'..model..'_'
        for _,c in ipairs(controls) do
            if not ids[c.id] then
                local note=GetResourceKvpString(prefix..c.id)
                local item={id=c.id,base=c.value,known=known[c.id],note=note or ''}
                rows[#rows+1]=item
                ids[c.id]=item
            end
        end
        labSerial=labSerial+1
        lab={token=labSerial,model=model,ped=ped,ids=ids,base=GetPedBodyShape(ped) or {},prefix=prefix}
        return {ok=true,token=labSerial,model=model,controls=rows}
    end
    if not lab or data.token~=lab.token then return {ok=false,error='Model changed. Reopen the lab.'} end
    if data.op=='leave' then
        local ok,why=SetPedBodyShape(ped,lab.base)
        if ok then lab=nil end
        return {ok=ok,error=why}
    end
    local item=lab.ids[data.id]
    if not item then return {ok=false,error='Unknown control on this ped.'} end
    if data.op=='note' then
        local text=data.note
        if type(text)~='string' or #text>400 or text:find('%c') then return {ok=false,error='Use one short line.'} end
        local key=lab.prefix..item.id
        if text=='' then DeleteResourceKvp(key) else SetResourceKvp(key,text) end
        return {ok=(GetResourceKvpString(key) or '')==text}
    end
    local value=data.offset
    if data.op~='try' or type(value)~='number' or value%1~=0 or math.abs(value)>50 then
        return {ok=false,error='Invalid preview offset.'}
    end
    local draft={}
    for id,v in pairs(lab.base) do draft[id]=v end
    if value~=0 then draft[item.id]=(draft[item.id] or 0)+value/100 end
    local ok,why=SetPedBodyShape(ped,draft)
    return {ok=ok,error=why}
end

RegisterNUICallback('characterScene', function(data, reply)
    if not opened or not inEntry or type(data) ~= 'table' or staging then return reply({ok = false}) end
    local action = data.action
    if action=='faceLab' then
        local ok,result=pcall(labRequest,data)
        return reply(ok and result or {ok=false,error='Could not inspect this model.'})
    end
    if lab and action~='camera' then
        if lab.ped==PlayerPedId() then SetPedBodyShape(lab.ped,lab.base) end
        lab=nil
    end
    if action=='body' then
        return reply({ok=bodyReady and shape(PlayerPedId(),data.body)})
    end
    if action=='wearing' then
        local preset=JDMEntry.find(JDMEntry.presets,data.preset)
        if not preset or GetEntityModel(PlayerPedId())~=tonumber(preset.model) then return reply({ok=false}) end
        return reply({ok=true,layers=wearingNow()})
    end
    if action=='parts' then
        if type(GetPlayerOutfit)~='function' then return reply({ok=false}) end
        local current=reportParts()
        local model=GetEntityModel(PlayerPedId())
        return reply({ok=true,report=(changes and ('Other slot differences\n'..changes..'\n\n') or '')..('Model %016X\nSlot      Item      Variant   Label (provisional)\n\nBefore edits\n%s\n\nCurrent\n%s%s'):format(
            model,originalParts or 'No edits captured yet',current,lastAttempt and ('\n\nLast failed read\n'..lastAttempt) or '')})
    end
    if action == 'close' then
        clearCamera()
        return reply({ok = true})
    end
    if action == 'camera' then
        if not camera then return reply({ok = false}) end
        orbit = (orbit + (data.turn == 'left' and -30 or data.turn == 'right' and 30 or 0)) % 360
        if data.reset then orbit, zoom, brightness, framing = 0, 1, 2.4, 'body' end
        if frames[data.frame] then framing = data.frame end
        if tonumber(data.zoom) then zoom = math.max(0.7,math.min(1.6,data.zoom)) end
        if tonumber(data.light) then brightness = math.max(0,math.min(10,data.light)) end
        if tonumber(data.angle) then orbit = data.angle % 360 end
        return reply({ok = framePreview()})
    end
    local preset = JDMEntry.find(JDMEntry.presets, data.preset)
    local destination = action == 'preview' and (JDMEntry.room or JDMEntry.studio) or JDMEntry.find(JDMEntry.spawns, data.destination)
    if not preset or not destination or (action ~= 'preview' and action ~= 'stage') then return reply({ok = false}) end
    if action == 'stage' and type(data.ticket) ~= 'number' then return reply({ok = false}) end
    local nativeBody = action == 'stage' and data.original == true
    if nativeBody then
        if not original or preset.group ~= original.group then return reply({ok=false,error='Original player unavailable for this model.'}) end
        preset = original
    end
    staging = true
    placement = nil
    CreateThread(function()
        local warning,bodyControls
        local ran, success, problem, unchanged, conflict = pcall(function()
            local sameModel=GetEntityModel(PlayerPedId())==tonumber(preset.model)
            local ped, err = applyPed(preset)
            if not ped then return false, err end
            local dressed,why,blocked,layers=dress(ped,preset,(nativeBody or data.defaultOnly) and {} or data.wear)
            if not dressed then return false,why,blocked and sameModel,layers end
            warning=why
            if bodyReady then
                local accepted
                accepted,bodyControls=shape(ped,not nativeBody and data.body or {})
                if not accepted then warning='Body preview unavailable on this model.' end
            end
            if (action == 'stage' or not camera or data.reposition) and not place(ped, destination)
                and not (action=='preview' and destination.interior and place(ped,JDMEntry.studio)) then
                return false, 'The location is taking too long to load. Try again or choose another.'
            end
            if data.reposition then orbit, zoom, brightness,viewForward = 0, 1, 2.4,nil end
            if frames[data.frame] then framing = data.frame end
            if action == 'preview' then
                for attempt=1,12 do
                    if not opened or PlayerPedId()~=ped then break end
                    if framePreview() then return true end
                    Wait(250)
                end
                return false, 'The preview camera could not start. Try again.'
            end
            clearCamera()
            placement = {ticket = data.ticket, destination = destination, original = nativeBody, defaultOnly=data.defaultOnly}
            return true
        end)
        staging = false
        if not ran then
            print(('[jdm_creator] Character scene failed: %s'):format(success))
            reply({ok = false, error = 'VI:MP could not prepare the character scene.'})
        else
            reply({ok = success == true, stopRetry=not success and lastAttempt~=nil and not unchanged, warning=warning, layerConflict=conflict, appliedWear=success and action=='preview' and data.wear or nil, bodyControls=bodyControls, unchanged=unchanged, originalGroup = original and original.group, error = not success and problem or nil})
        end
    end)
end)

RegisterNUICallback('characterRequest', function(data, reply)
    if not opened or type(data) ~= 'table' or pending then
        return reply({ok = false, error = 'A character request is already in progress.'})
    end
    if data.action == 'enter' and (not placement or placement.ticket ~= data.ticket) then
        return reply({ok = false, error = 'Load your spawn before entering.'})
    end
    sequence = sequence + 1
    local request = sequence
    pending = {id = request, reply = reply, ticket = data.ticket}
    TriggerServerEvent('jdm_creator:characterRequest', request, data)
    SetTimeout(10000, function()
        if not pending or pending.id ~= request then return end
        local expired = pending
        pending = nil
        expired.reply({ok = false, retry = true, error = 'The server did not answer. Try again.'})
    end)
end)

-- VI:MP 0.3.1 keeps its join overlay at 88% until the game has faded in.
-- Only intervene after a committed character selection and streamed collision.
local function finishWorldEntry()
    local attempted = false
    for tick = 1, 40 do
        Wait(250)
        if inEntry then return end
        local ped = PlayerPedId()
        local valid = ped ~= 0 and DoesEntityExist(ped)
        local collision = valid and HasCollisionLoadedAroundEntity(ped)
        local loading = GetIsLoadingScreenActive()
        local faded = IsScreenFadedIn()
        if tick == 1 or tick == 40 or (valid and not loading and faded) then
            print(('[jdm_creator] Entry ped=%s collision=%s loading=%s fadedIn=%s'):format(
                tostring(valid), tostring(collision), tostring(loading), tostring(faded)))
        end
        if valid and not loading and faded then return end
        if tick >= 4 and tick < 40 and collision and loading and not attempted then
            attempted = true
            print('[jdm_creator] Closing game loading screen after confirmed spawn')
            ShutdownLoadingScreen()
        end
    end
end

local activeTicket
RegisterCommand('switchcharacter',function()
    if activeTicket and not inEntry then TriggerServerEvent('jdm_creator:requestLogout') end
end,false)
if JDMEntry.switchKey and type(RegisterKeyMapping)=='function' then
    RegisterKeyMapping('switchcharacter','Return to character selection','keyboard',JDMEntry.switchKey)
end
RegisterNetEvent('jdm_creator:characterResponse', function(request, response)
    if not pending or pending.id ~= request or type(response) ~= 'table' then return end
    local reply, ticket = pending.reply, pending.ticket
    pending = nil
    if response.ok and response.entered then
        activeTicket=ticket
        local destination = placement and placement.destination
        useOriginal = placement and placement.original
        currentLook = response.entered.appearance
        if placement and placement.defaultOnly and currentLook then currentLook.wear={} end
        placement = nil
        release()
        focus(false)
        if destination then CreateThread(finishWorldEntry) end
        if destination then TriggerEvent('playerSpawned', destination) end
    end
    reply(response)
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if bodyReady then shape(PlayerPedId(),{}) end
    clearCopies()
    if inEntry then release() end
    if opened then focus(false) end
end)

local restoring, generation = false, 0
RegisterNetEvent('jdm_creator:checkLogout',function(ticket)
    if inEntry or not activeTicket or activeTicket~=ticket then return end
    local ped=PlayerPedId()
    local reason
    if pending or staging or restoring or GetPlayerModelChangeState()~=0 then
        reason='Wait for the character to finish loading.'
    elseif ped==0 or not DoesEntityExist(ped) or IsEntityDead(ped) then
        reason='Respawn before switching characters.'
    elseif IsPedInAnyVehicle(ped,false,false,false) then
        reason='Step out of the vehicle before switching characters.'
    end
    if reason then return SendNUIMessage({type='creatorHint',message=reason}) end
    TriggerServerEvent('jdm_creator:confirmLogout',ticket)
end)

RegisterNetEvent('jdm_creator:backToSlots',function(ticket)
    if inEntry or not activeTicket or activeTicket~=ticket then return end
    inEntry=true
    clearCopies()
    if bodyReady then shape(PlayerPedId(),{}) end
    activeTicket,currentLook,useOriginal,heldPed,placement,light=nil,nil,nil,nil,nil,nil
    orbit,framing,zoom,brightness=0,'body',1,2.4
    TriggerEvent('jdm_creator:leavingCharacter')
    hold(PlayerPedId())
    CreateThread(entryLoop)
    SendNUIMessage({type='jdmReturnToSlots'})
end)

local function restore()
    if inEntry or not currentLook then return end
    generation = generation + 1
    if restoring then return end
    restoring = true
    CreateThread(function()
        local started
        repeat
            started = generation
            Wait(600)
            if inEntry or not currentLook then break end
            local preset = useOriginal and original or JDMEntry.find(JDMEntry.presets,currentLook.jdm_ped)
            local ok, result, reason = pcall(function()
                if not preset then return false, 'Unknown character model.' end
                local ped, err = applyPed(preset)
                if not ped then return false, err end
                local dressed,why=dress(ped,preset,useOriginal and {} or currentLook.wear)
                if dressed and bodyReady then shape(ped,not useOriginal and currentLook.body or {}) end
                return dressed,why
            end)
            if not ok or not result then
                print('[jdm_creator] Appearance reload failed: '..tostring(reason or result))
            end
        until generation == started
        restoring = false
    end)
end

AddEventHandler('vimp-death:respawned',restore)
RegisterNetEvent('jdm_creator:restoreLook',function(id,wear)
    if inEntry then return end
    useOriginal = false
    currentLook = {jdm_ped=id,wear=wear,body=currentLook and currentLook.body}
    restore()
end)

RegisterCommand('jdmroom',function()
    if inEntry then return end
    local ped=PlayerPedId()
    local p=GetEntityCoords(ped,false)
    local line=('room = {interior=true, x=%.3f, y=%.3f, z=%.3f, heading=%.2f},'):format(p.x,p.y,p.z,GetEntityHeading(ped))
    print(line)
    SendNUIMessage({type='creatorHint',message=line})
end,false)



