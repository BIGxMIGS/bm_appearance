function BMStores.trace(...) if BMConfig.debug then print(...) end end
local sequence = 0
local pending, activeTicket
local restoring, generation = false, 0
local opened = false
local inEntry = true
local heldPed
local camera, viewForward, viewPed
local placement, previewSite, preparedLast
local staging = false
local pedTurn, framing, zoom = 0, 'body', 1.24
local currentLook, pedMenu, selectedCitizen
local centreX,centreY,aspect,freeHeight,freeWidth=0.5,0.5,16/9,1,1
local frames = {
    hands={distance=1.3,height=-0.10},
    arms={distance=1.55,height=0.23},
    body = {distance=3.35, height=0.0},
    legs = {distance=1.85,height=-0.43},
    feet = {distance=1.05,height=-0.78},
    upper = {distance=1.8, height=0.34},
    face = {distance=0.98, height=0.66}
}

local function setLayout(layout)
    if type(layout)~='table' then return end
    local function clamp(v,lo,hi,default) return math.min(hi,math.max(lo,tonumber(v) or default)) end
    centreX=clamp(layout.x,0.15,0.97,0.5)
    centreY=clamp(layout.y,0.15,0.85,0.5)
    aspect=clamp(layout.aspect,0.6,5,16/9)
    freeHeight=clamp(layout.h,0.28,1,1)
    freeWidth=clamp(layout.w,0.1,1,1)
end
local function hold(ped)
    if heldPed == ped then return end
    heldPed = ped
    if ped ~= 0 then
        FreezeEntityPosition(ped, true)
        SetEntityInvincible(ped, true)
    end
end

local pinnedRoom
local function releaseRoom()
    if pinnedRoom then UnpinInterior(pinnedRoom) end
    pinnedRoom=nil
end

-- The preview camera keeps its original axis. UI turns are degrees, but
-- VI:MP entity headings (including the HOME capture) are radians.
local posedPed,poseTicks,appliedLens,anchor
local headTargetAvailable=type(SetIkTarget)=='function'
local function freePose()
    if posedPed and DoesEntityExist(posedPed) then
        TaskClearLookAt(posedPed)
        SetPedCanHeadIk(posedPed,true)
        SetPedCanUseAutoConversationLookat(posedPed,true)
        SetPedCanPlayAmbientAnims(posedPed,true)
        SetPedCanPlayAmbientBaseAnims(posedPed,true)
        if pedMenu and posedPed==PlayerPedId() then SetEntityHeading(posedPed,pedMenu.heading) end
    end
    posedPed=nil
end

local warm={models={},attempts=0}
function warm.stopLean()
    local ped=warm.lean
    warm.lean=nil
    if ped and ped==PlayerPedId() and DoesEntityExist(ped) then
        pcall(ClearPedTasksImmediately,ped,false,false)
    end
end
function warm.startLean(ped)
    local site=previewSite
    if not site or not site.wall or not site.scenario or not TaskStartScenarioInPlaceHash then return end
    freePose()
    SetEntityHeading(ped,site.heading)
    ClearPedTasksImmediately(ped,false,false)
    local ok=pcall(TaskStartScenarioInPlaceHash,ped,site.scenario,-1,true,false,0,false)
    if ok then warm.lean=ped end
end
local function posePreview(ped,force)
    if previewSite and previewSite.wall and not pedMenu then return end
    local site=pedMenu or previewSite
    if not site or ped==0 or not DoesEntityExist(ped) then return end
    if posedPed~=ped then
        freePose()
        posedPed,poseTicks,force=ped,0,true
    end
    if force or poseTicks==0 then
        if force or not headTargetAvailable then TaskClearLookAt(ped) end
        SetPedCanHeadIk(ped,headTargetAvailable)
        SetPedCanUseAutoConversationLookat(ped,false)
        SetPedCanPlayAmbientAnims(ped,false)
        SetPedCanPlayAmbientBaseAnims(ped,false)
    end
    poseTicks=(poseTicks+1)%15
    -- The sidebar shifts the lens sideways. Aim from the ped to the lens,
    -- not along the camera axis, and preserve the user's rotation offset.
    local front=site.heading
    local c=appliedLens
    if camera and c and anchor and viewPed==ped then
        local dx=c.tx+c.x*c.distance-anchor.x
        local dy=c.ty+c.y*c.distance-anchor.y
        front=math.atan(-dx,dy)
    end
    local target=(front-math.rad(pedTurn))%(2*math.pi)
    if force or math.cos(GetEntityHeading(ped)-target)<.99996 then
        SetEntityHeading(ped,target)
    end
    -- Renew the head target each tick. Keep it at eye level even when
    -- framing shoes, and rotate it with the ped during a profile view.
    if headTargetAvailable and camera and anchor and viewPed==ped then
        local gaze=vector3(anchor.x-3*math.sin(target),anchor.y+3*math.cos(target),anchor.z+frames.face.height)
        local ok,why=pcall(SetIkTarget,ped,1,0,-1,gaze,0,0,0)
        if not ok then
            headTargetAvailable=false
            SetPedCanHeadIk(ped,false)
            print('[bm_appearance] Head target unavailable: '..tostring(why))
        end
    end
end

local function clearCamera()
    if warm.clearWall then warm.clearWall() end
    warm.stopLean()
    warm.flying=nil
    freePose()
    releaseRoom()
    previewSite,appliedLens=nil,nil
    if not camera then return end
    RenderScriptCams(false, false, 0, true, false, 0)
    if DoesCamExist(camera) then DestroyCam(camera, false) end
    camera,viewForward,viewPed = nil,nil,nil
end

-- Keep at most the five saved models resident during selection. No
-- character is activated and no preview outfit is published on this path.

-- Request the fixed interior while the UI is fetching the character list.
function warm.room()
    local site=BMConfig.room
    if not site or not site.fixed or not site.interior or pedMenu then return end
    local at=vector3(site.x,site.y,site.z)
    RequestCollisionAtCoord(at)
    local id=GetInteriorAtCoords(at)
    if id and id~=0 and IsValidInterior(id) and pinnedRoom~=id then
        releaseRoom()
        PinInteriorInMemory(id)
        pinnedRoom=id
    end
end
-- The selector can change ped handles mid-load. Hide only the local preview.
function warm.mask(ped)
    if not ped or ped==0 or not DoesEntityExist(ped) then return end
    if SetEntityLocallyInvisible then return SetEntityLocallyInvisible(ped) end
    if not SetEntityAlpha or not ResetEntityAlpha then return end
    warm.masked=warm.masked or {}
    local model=GetEntityModel(ped)
    local record=warm.masked[ped]
    local alpha=GetEntityAlpha and GetEntityAlpha(ped) or 255
    if not record or record.model~=model then
        warm.masked[ped]={model=model,alpha=alpha}
    end
    if alpha~=0 then SetEntityAlpha(ped,0,false) end
end
function warm.reveal()
    warm.loadingRoster=nil
    local masked=warm.masked
    warm.masked=nil
    -- A preview may switch handles several times. Restore only the entities
    -- masked by this transition, including any parked for later reuse.
    for ped,record in pairs(masked or {}) do
        pcall(function()
            if not DoesEntityExist(ped) or GetEntityModel(ped)~=record.model then return end
            if GetEntityAlpha and GetEntityAlpha(ped)~=0 then return end
            if record.alpha==255 then ResetEntityAlpha(ped)
            elseif record.alpha>0 then SetEntityAlpha(ped,record.alpha,false) end
        end)
    end
end
-- An inherited local preview can already be transparent before warm.mask.
-- Repair only that confirmed model after its camera is ready.
function warm.recoverPreview(ped,model,active)
    local function current()
        return active() and not warm.loadingRoster and ped~=0 and ped==PlayerPedId()
            and DoesEntityExist(ped) and GetEntityModel(ped)==model
    end
    if not GetEntityAlpha or not current() or GetEntityAlpha(ped)~=0 then return end
    Wait(0)
    if not current() or GetEntityAlpha(ped)~=0 then return end
    if ResetEntityAlpha then pcall(ResetEntityAlpha,ped) end
    Wait(0)
    if current() and GetEntityAlpha(ped)==0 and SetEntityAlpha then
        pcall(SetEntityAlpha,ped,255,false)
        Wait(0)
    end
end
function warm.visibilityWarning(ped)
    if not ped or ped==0 or not DoesEntityExist(ped) then return 'Preview entity missing.' end
    if GetEntityAlpha and GetEntityAlpha(ped)==0 then return 'Preview is fully transparent.' end
    if IsEntityVisible and IsEntityVisible(ped)==false then return 'Preview entity is hidden.' end
end
function warm.clear()
    warm.reveal()
    for model in pairs(warm.models) do pcall(SetModelAsNoLongerNeeded,model) end
    warm.models,warm.attempts,warm.done={},0,false
end
function warm.request()
    if warm.done or warm.attempts>=3 or not RequestModel or not SetModelAsNoLongerNeeded then return end
    local now=GetGameTimer()
    if warm.attempts>0 and now-warm.last<1200 then return end
    warm.last,warm.attempts=now,warm.attempts+1
    TriggerServerEvent('bm_appearance:characterRequest',-1,{action='warmModels'})
end
function warm.receive(response)
    if not inEntry or warm.done or warm.attempts==0 or not response.ok then return end
    warm.done=true
    for i,id in ipairs(response.models or {}) do
        if i>5 then break end
        local preset=BMConfig.find(BMConfig.presets,id)
        if preset and not warm.models[preset.model] and pcall(RequestModel,preset.model,false) then
            warm.models[preset.model]=true
        end
    end
end
local function release()
    warm.clear()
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
        if opened and ped ~= 0 and DoesEntityExist(ped) then hold(ped) end
        if warm.loadingRoster then pcall(warm.mask,ped) end
        if opened and camera and not warm.flying then
            -- VI:MP freeroam can drop script rendering without deactivating the handle.
            -- Keep the same transform during outfit loads and renew only while open.
            RenderScriptCams(true,false,0,true,false,0)
            if warm.middle and not staging and GetGameTimer()>=(warm.nextCheck or 0) then
                warm.nextCheck=GetGameTimer()+750
                for _,item in pairs(warm.extras) do
                    if item.ped and warm.visibilityWarning(item.ped) then warm.showExtra(item) end
                end
            end
            if framePreview and not staging then
                posePreview(ped,false)
                framePreview(true)
            end
        end
        Wait(0)
    end
end
CreateThread(entryLoop)
-- Use the scene lighting throughout the preview, including camera resets.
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

-- Test world geometry and props, excluding the player. A pending or invalid
-- result is never treated as clear. Limit the search to the initial preview.
local function studioProbe(ped,a,b,radius)
    local handle=StartShapeTestCapsule(a,b,radius,17,ped,7)
    if not handle or handle==0 then return nil end
    for tick=1,6 do
        Wait(0)
        local state,hit,pos,normal=GetShapeTestResult(handle,Citizen.PointerValueInt(),
            Citizen.PointerValueVector(),Citizen.PointerValueVector(),Citizen.PointerValueInt(),false)
        if state==2 then return hit~=0,pos,normal end
        if state~=1 then break end
    end
end

local function findStudioSpot(ped,site,id)
    if not StartShapeTestCapsule or not GetShapeTestResult or not Citizen or not Citizen.PointerValueVector then
        return nil,'probe unavailable'
    end
    local deadline=GetGameTimer()+2200
    for _,offset in ipairs({{0,0},{-2,0},{2,0},{0,-2},{0,2},{-2,-2},{2,2},{2,-2},{-2,2}}) do
        local x,y,z=site.x+offset[1],site.y+offset[2],site.z
        local function point(h)return vector3(x,y,z+h)end
        if GetGameTimer()>deadline then break end
        local floor,contact,normal=studioProbe(ped,point(-.42),point(-1.55),.04)
        if floor and normal.z>.88 and math.abs(contact.z+.99-z)<.36 then
            z=contact.z+.99
            if GetInteriorAtCoords(point(0))==id and studioProbe(ped,point(-.51),point(.54),.43)==false then
                for _,turn in ipairs({0,180,90,270})do
                    local heading=(site.heading+math.rad(turn))%(2*math.pi)
                    local a=heading
                    local dx,dy=-math.sin(a),math.cos(a)
                    -- Cover the long roster shot, offset editor lens and low footwear view.
                    local function clear(distance,side,h)
                        local endPoint=vector3(x+dx*distance+dy*side,y+dy*distance-dx*side,z+h)
                        return studioProbe(ped,point(h),endPoint,.15)==false
                    end
                    if clear(5.4,1.15,0) and clear(4,1.75,.2) and clear(1.7,.6,-.67) then
                        return {x=x,y=y,z=z,heading=heading,interior=true,label=site.label}
                    end
                end
            end
        end
    end
    return nil,'no clear position'
end

local function place(ped, destination)
    local x, y = destination.x, destination.y
    local hint = destination.z or 35.0
    local at = vector3(x, y, hint)
    SetFocusPosAndVel(at, vector3(0.0, 0.0, 0.0))
    SetEntityCoordsNoOffset(ped, at, false, false, false, -1.0)
    local deadline = GetGameTimer() + 6500
    if destination.exact and destination~=BMConfig.fixedSpawn then
        repeat
            RequestCollisionAtCoord(at)
            Wait(50)
            if HasCollisionLoadedAroundEntity(ped) then
                SetEntityCoordsNoOffset(ped,at,false,false,false,-1.0)
                SetEntityHeading(ped,destination.heading or 0.0)
                ClearFocus()
                return true
            end
        until GetGameTimer()>=deadline
        ClearFocus()
        if destination.wall then return false end
        return place(ped,BMConfig.fixedSpawn)
    end
    if destination.interior then
        SetEntityHeading(ped,destination.heading)
        local entityId,coordId,collision,ready
        local stableCollision=0
        repeat
            RequestCollisionAtCoord(at)
            Wait(100)
            entityId=GetInteriorFromEntity(ped)
            coordId=GetInteriorAtCoords(at)
            local id=entityId and entityId~=0 and IsValidInterior(entityId) and entityId or coordId
            collision=HasCollisionLoadedAroundEntity(ped)
            if id and id~=0 and IsValidInterior(id) then
                stableCollision=0
                if pinnedRoom~=id then
                    releaseRoom()
                    PinInteriorInMemory(id)
                    pinnedRoom=id
                end
                ready=IsInteriorReady(id)
                if collision and ready then break end
            else
                -- Some walkable locations have collision but no interior ID.
                stableCollision=collision and (stableCollision+1) or 0
                ready=destination.fixed and stableCollision>=10 or false
                if ready then break end
            end
        until GetGameTimer() >= deadline
        ClearFocus()
        BMStores.trace(('[bm_appearance] Room %s entity=%s coords=%s collision=%s ready=%s'):format(
            destination.label or 'custom',tostring(entityId),tostring(coordId),tostring(collision),tostring(ready)))
        if collision and ready then
            if not destination.scout then return true end
            local ok,spot,reason=pcall(findStudioSpot,ped,destination,pinnedRoom)
            if ok and spot then
                SetEntityCoordsNoOffset(ped,vector3(spot.x,spot.y,spot.z),false,false,false,-1.0)
                SetEntityHeading(ped,spot.heading)
                BMStores.trace(('[bm_appearance] Studio %s at %.2f %.2f %.2f heading %.0f'):format(
                    spot.label,spot.x,spot.y,spot.z,spot.heading))
                return true,spot
            end
            print('[bm_appearance] Studio '..destination.label..' skipped, '..tostring(ok and reason or spot))
        end
        releaseRoom()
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
    if destination.z and not destination.probeGround and HasCollisionLoadedAroundEntity(ped) then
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
    [0xF8BB65BE]='Torso armour',[0x62835DE4]='Armour loadout',
    [0xE193801E]='Leg holster',[0x9BD332FB]='Shoulder holster',
    [0x8C8F5410]='Genital hair',[0x2A7A13A4]='Body genitals',
    [0x904BB7CE]='Leg hair',[0xB7F3ECA1]='Fingernails',
    [0x2B7F9BC8]='Skin tone',[0x435C1AA9]='Beard colour',[0x44D2709F]='Beard',
    [0x7C50AD43]='Brows',[0x83A664E7]='Lashes',
    [0x83BC550A]='Hair colour',[hairSlot]='Hair',[0x96EDAE5C]='Teeth',
    [0xBB5A1E47]='Lash colour',[0xBC5D1108]='Brow colour',
    [0xF87BA513]='Eye caps',[0xA228CC57]='Body hair',
    [0x13CF4B00]='Armpit hair',[0xB1B19590]='Teeth accessories',[0xBF718B3A]='Wraps'
}
if BMOutfit and BMOutfit.enabled() then
    local ok,index=pcall(function()
        return json.decode(LoadResourceFile(GetCurrentResourceName(),'shared/item_slots.json'))
    end)
    if ok and type(index)=='table' then
        for id,c in pairs(index) do
            if type(id)=='string' and type(c)=='string' and #id==8 and #c==8 and tonumber(id,16) and tonumber(c,16) and tonumber(c,16)~=0 then
                slots[tonumber(id,16)]=tonumber(c,16)
            end
        end
    end
end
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
for code,label in pairs(BMConfig.underwearSlots) do labels[tonumber(code,16)]=label end
for code,label in pairs(BMConfig.removable) do
    local slot=tonumber(code,16)
    labels[slot]=label
end
-- A shop item can have no native slot before streaming. Use the
-- catalogue only to plan these four edits. Verify the actual worn slot separately.
local cosmeticSlots={Hair=hairSlot,['Hair colour']=0x83BC550A,
    ['Facial hair']=0x44D2709F,['Beard colour']=0x435C1AA9}
local function plannedSlot(hash,item)
    local slot=slotOf(hash)
    if slot==0 and type(SetPlayerOutfitPiece)=="function" and item and item.group==item.slot then
        return cosmeticSlots[item.slot] or 0
    end
    return slot
end
local function wornSlot(part)
    if BMOutfit and BMOutfit.enabled() and math.tointeger(part.category or 0) and (part.category or 0)~=0 then
        return part.category & 0xffffffff
    end
    local slot=slotOf(part.hash)
    if slot~=0 then return slot end
    local item=byHash[part.hash]
    local reported=math.tointeger(part.category or 0)
    if item and reported and (reported & 0xffffffff)==cosmeticSlots[item.slot] then
        return reported & 0xffffffff
    end
    return 0
end
-- Only extended clients expose a direct component probe and fresh variant capture.
-- Keep verification private to the creator. Never alter the network snapshot.
local reader={}
function reader.reset(ped,model)
    reader.ped,reader.model=ped,model
    reader.n,reader.wins,reader.savedMs=0,0,0
    reader.fast,reader.untilTime,reader.disabled=false,nil,false
end
function reader.active(ped,model)
    if reader.ped~=ped or reader.model~=model then reader.reset(ped,model) end
    return type(JdmActiveRead)=='function' and not reader.disabled
end
function reader.outfit()
    local s=reader.sample
    if s then
        if GetGameTimer()-s.at<110 and PlayerPedId()==s.ped and GetEntityModel(s.ped)==s.model then return s.rows end
        reader.sample=nil
    end
    -- Bridge the asynchronous cache after a successful early confirmation.
    if not reader.untilTime then return GetPlayerOutfit() or {} end
    local ped=PlayerPedId()
    if reader.active(ped,GetEntityModel(ped)) and reader.untilTime and GetGameTimer()<reader.untilTime then
        local rows=JdmActiveRead(reader.ped)
        if rows and #rows>0 then return rows end
        reader.disabled=true
    end
    reader.untilTime=nil
    return GetPlayerOutfit() or {}
end
local unavailableCosmetics
local function checkCosmetics()
    if unavailableCosmetics then return unavailableCosmetics end
    local missing={}
    local found=false
    for _,item in ipairs(wardrobe) do
        local expected=cosmeticSlots[item.slot]
        if expected and item.slot~='Hair' then
            local actual=slotOf(tonumber(item.id,16))
            if actual~=expected then missing[item.id]=true else found=true end
        end
    end
    if found then unavailableCosmetics=missing end
    return unavailableCosmetics
end
local function reportParts(captured)
    local lines,occupied,count,unknown={},{},0,0
    for _,it in ipairs(captured or reader.outfit()) do
        local s=wornSlot(it)
        if captured and s==0 then s=(math.tointeger(it.category) or 0)&0xffffffff end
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
local legacy=BMConfig.allowLegacyReplacement and type(SetPlayerOutfitItem)=='function'
local function applyItem(hash,variant,remove)
    reader.sample=nil
    if direct then return pieceWriter(hash,variant,remove) end
    if legacy and not remove then return SetPlayerOutfitItem(hash,variant) end
    return false,'not available'
end
if type(GetPlayerOutfit)=='function' and (direct or legacy) then
    for id,item in pairs(BMConfig.npcPieces or {}) do byHash[tonumber(id,16)]=item end
    wardrobe = BMConfig.loadWardrobe()
    for _,item in ipairs(wardrobe) do byHash[tonumber(item.id,16)] = item end
end
-- Keep one reset baseline per native tattoo slot. Saved keys remain item-specific.
local function editSlot(item,hash)
    if item.group~='Tattoos' then return item.slot end
    local slot=slotOf(hash)
    return slot~=0 and ('tattoo:%08X'):format(slot) or item.slot
end
local wardrobeError
if type(GetPlayerOutfit)~='function' then
    wardrobeError='This client cannot read outfits (GetPlayerOutfit unavailable).'
elseif not (direct or legacy) then
    wardrobeError='No clothing editor available. Check SetPlayerOutfitItem support and allowLegacyReplacement.'
elseif #wardrobe==0 then
    wardrobeError='Wardrobe catalogue empty. Check bm_appearance/shared/wardrobe.json.'
end
if wardrobeError then print('[bm_appearance] '..wardrobeError) end

-- Lab 2 Plus. Only send one item and an explicit mode to the patched client.
local bodyBaseline = {}
local originals, owner, ownerModel = {}, nil, nil
local function captureSlots(rows)
    local result={}
    for _,part in ipairs(rows or reader.outfit()) do
        local category=wornSlot(part)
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

-- GetPlayerOutfitNow reads the current ped. GetPlayerOutfit can still be the last model's snapshot.
function reader.live(ped,model,allowMissingBody)
    if PlayerPedId()~=ped or GetEntityModel(ped)~=model then return end
    local ok,rows
    if type(GetPlayerOutfitNow)=='function' then ok,rows=pcall(GetPlayerOutfitNow)
    elseif type(JdmActiveRead)=='function' then ok,rows=pcall(JdmActiveRead,ped) end
    if not ok or type(rows)~='table' or #rows==0 or #rows>64 then return end
    for _,part in ipairs(rows) do
        if type(part)~='table' or type(part.hash)~='number' or part.hash==0 then return end
    end
    local parts=captureSlots(rows)
    if not allowMissingBody then
        for slot in pairs(anatomy) do if not parts[slot] then return end end
    end
    return rows,parts
end
function reader.equal(a,b)
    if not a or not b then return false end
    for slot,part in pairs(a) do if not part or not matches(b[slot],part) then return false end end
    for slot in pairs(b) do if not a[slot] then return false end end
    return true
end
function reader.bridge(ped,model,rows)
    reader.sample={ped=ped,model=model,rows=rows,at=GetGameTimer()}
end
function reader.ready(ped,model)
    if not changedAt then return end
    -- Legacy clients only refresh their cached outfit about once per second.
    local deadline=changedAt+1800
    local previous,count
    if GetGameTimer()<deadline and (GetPlayerOutfitNow or JdmActiveRead) then
        repeat
            if PlayerPedId()~=ped or GetEntityModel(ped)~=model then return end
            local rows,parts=reader.live(ped,model)
            if rows and count==#rows and reader.equal(previous,parts) then
                reader.bridge(ped,model,rows)
                if BMConfig.debug then print(('[BM] Outfit ready after %d ms'):format(GetGameTimer()-changedAt)) end
                changedAt=nil
                return
            end
            previous,count=parts,rows and #rows
            if GetGameTimer()+115>deadline then break end
            Wait(115)
        until GetGameTimer()>=deadline
    end
    if GetGameTimer()<deadline then Wait(deadline-GetGameTimer()) end
    changedAt=nil
end


-- Benchmark time to a verified change, not time to fetch an old cache entry.
-- Never infer a variant from a component. Require a fresh outfit confirmation.
function reader.check(probe,category,target,before)
    local now=GetGameTimer()
    local elapsed=now-probe.start
    local hit=JdmActiveRead(reader.ped,category,target.hash)
    if hit==nil or (probe.ready and not hit) then
        reader.disabled=true
        BMStores.trace('[BM reader] VI:MP fallback, component unavailable or unstable')
        return captureSlots(),true
    end
    if hit and probe.hit and not probe.ready then
        local rows=JdmActiveRead(reader.ped)
        local fresh=rows and captureSlots(rows)
        if fresh and matches(fresh[category],target) then
            local clean=true
            for slot,part in pairs(before) do
                if slot~=category and part and not matches(fresh[slot],part) then clean=false break end
            end
            if clean then
                probe.ready=GetGameTimer()-probe.start
                if reader.fast then
                    reader.untilTime=GetGameTimer()+1200
                    BMStores.trace(('[BM reader] confirmed %08X in %d ms'):format(category,probe.ready))
                    return fresh,true
                end
            end
        elseif not fresh or reader.fast or (fresh[category] and fresh[category].hash==target.hash) then
            reader.disabled=true
            return captureSlots(),true
        end
    end
    probe.hit=hit
    -- After an accelerated change, the cache may still contain an older
    -- selection of this very item. Never accept that stale A -> B -> A.
    if reader.fast and reader.untilTime and now<reader.untilTime and elapsed<200 then
        return before,false
    end
    local ordinary=captureSlots()
    if matches(ordinary[category],target) then
        if not hit then reader.disabled=true end
        if not reader.fast then
            reader.n=reader.n+1
            local delta=probe.ready and elapsed-probe.ready or 0
            if delta>=100 then reader.wins=reader.wins+1 end
            reader.savedMs=reader.savedMs+delta
            if reader.n==6 then
                reader.fast=not reader.disabled and reader.wins>=4 and reader.savedMs>=900
                reader.disabled=not reader.fast
            end
            BMStores.trace(('[BM reader] %d/6 slot %08X direct %s ms cached %d ms wins %d fast %s'):format(
                reader.n,category,tostring(probe.ready or 'pending'),elapsed,reader.wins,tostring(reader.fast)))
        end
        return ordinary,true
    end
    return ordinary,elapsed>=1200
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
local pairedTop={} -- Tank and T-shirt selections now have independent saved slots.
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

-- beta.6 / #240. Keep slot, hash and variant together, including the exact
-- style of model-supplied garments. Never use a saved hash to invent an item.
local function styleKey(slot,hash)
    return ('s%08X%08X'):format(slot,hash)
end
local function variantFor(styles,slot,hash)
    local value=type(styles)=='table' and styles[styleKey(slot,hash)]
    if type(value)=='string' and #value==8 and value:match('^%x+$') then return tonumber(value,16) end
end
local function readStyles(parts)
    local saved={}
    for slot,part in pairs(parts) do
        if part then saved[styleKey(slot,part.hash)]=('%08X'):format(part.variant or 0) end
    end
    return next(saved) and saved or nil
end
local function restoreStyles(ped,model,styles,parts,rebuild)
    -- SetPlayerOutfit replaces everything. Only replay when the list is
    -- complete and matches the same model's verified slot and item set.
    if type(styles)~='table' or not SetPlayerOutfit or not SetGameMouseBlocked or
        not GetPedBodyControls or next(omitted) or outstanding then return parts end
    local hashes,variants,prior,wanted={},{},{},{}
    local original,ordered={},{}
    -- Keep relative order within both sets. The rollback uses the untouched order.
    for _,item in ipairs(reader.outfit()) do
        original[#original+1]=item.hash
        prior[#prior+1]=item.variant or 0
        if not anatomy[slotOf(item.hash)] then ordered[#ordered+1]=item end
    end
    for i,hash in ipairs(original) do
        if anatomy[slotOf(hash)] then ordered[#ordered+1]={hash=hash,variant=prior[i]} end
    end
    local count,changed=0,false
    for _ in pairs(styles) do count=count+1 end
    local worn=ordered
    if count==0 or count>64 or #worn~=count then return parts end
    for i,item in ipairs(worn) do
        local slot=wornSlot(item)
        local v=variantFor(styles,slot,item.hash)
        if not v or slot==0 or wanted[slot] or not matches(parts[slot],item) then return parts end
        if pack(v)~=pack(item.variant or 0) then
            if anatomy[slot] or not BMConfig.removalSlot(('off:%08X'):format(slot)) then return parts end
            changed=true
        end
        hashes[i],variants[i]=item.hash,v
        wanted[slot]={hash=item.hash,variant=v}
    end
    for slot in pairs(anatomy) do if not wanted[slot] then return parts end end
    for slot in pairs(parts) do if not wanted[slot] then return parts end end
    local function current() return ped==PlayerPedId() and model==GetEntityModel(ped) end
    if (not changed and not rebuild) or not current() then return parts end
    local function apply(items,values,expected,repair)
        reader.sample=nil
        if not current() or not SetPlayerOutfit(items,values) then return nil,'refused' end
        local deadline=GetGameTimer()+10000
        local stable,attempts=nil,0
        local tried={}
        local nextRepair=GetGameTimer()+2400
        repeat
            Wait(150)
            if not current() then return nil,'changed' end
            local snapshot=captureSlots()
            local valid,body,candidate=true,true,nil
            for slot,part in pairs(expected) do
                if not matches(snapshot[slot],part) then
                    valid=false
                    if anatomy[slot] then body=false
                    elseif not tried[slot] and snapshot[slot]~=false and
                        (slot==hairSlot or slot==0x83BC550A or BMConfig.removalSlot(('off:%08X'):format(slot))) then
                        candidate=slot
                    end
                end
            end
            for slot in pairs(snapshot) do if not expected[slot] then valid=false end end
            if valid then
                stable=stable or GetGameTimer()
                -- The initial cached read can still be the pre-rebuild look.
                if GetGameTimer()-stable>=1100 and GetGameTimer()>=nextRepair then return snapshot end
            else
                stable=nil
                if repair and direct and body and candidate and attempts<4 and GetGameTimer()>=nextRepair then
                    local target=expected[candidate]
                    local accepted,reason=applyItem(target.hash,target.variant,false)
                    if accepted or reason~='busy' then
                        attempts=attempts+1
                        tried[candidate]=true
                        nextRepair=GetGameTimer()+1600
                    end
                end
            end
        until GetGameTimer()>=deadline
    end
    local result,why=apply(hashes,variants,wanted,true)
    if result then return result,nil,true end
    if why=='refused' then return parts,'The game declined the saved styles. Using current colours.' end
    if current() and apply(original,prior,parts,false) then return parts,'Saved styles did not settle. Restored previous colours.' end
    return nil,'Could not verify outfit styles. Reload the preview.'
end
-- Only combine validated edits on a fresh roster model. Preserve all other live items.
function reader.whole(ped,model,worn,plan)
    if not warm.loadingRoster or not direct or not SetPlayerOutfit or not GetPedBodyControls
        or not SetGameMouseBlocked or #plan<2 or next(originals) or next(omitted) or outstanding
        or not (GetPlayerOutfitNow or JdmActiveRead) then return end
    local sample=reader.sample
    if not sample or sample.ped~=ped or sample.model~=model or GetGameTimer()-sample.at>115 then
        local rows,parts=reader.live(ped,model)
        if not rows or not reader.equal(worn,parts) then return end
        sample={rows=rows}
    end
    if not reader.equal(worn,captureSlots(sample.rows)) then return end
    local expected,old,prior,ids,variants={},{},{},{},{}
    local function append(part)
        ids[#ids+1]=part.hash
        variants[#variants+1]=part.variant or 0
    end
    for i,part in ipairs(sample.rows) do
        local slot=slotOf(part.hash)
        if slot==0 or expected[slot] or not worn[slot] or worn[slot].hash~=part.hash then return end
        old[i],prior[i]=part.hash,part.variant or 0
        expected[slot]=worn[slot]
    end
    for slot in pairs(anatomy) do if not expected[slot] then return end end
    for _,edit in ipairs(plan) do
        local slot,target=edit.category,edit.target
        if edit.reset or target.empty or anatomy[slot] or slotOf(target.hash)~=slot then return end
        expected[slot]=target
    end
    for _,part in ipairs(sample.rows) do
        local slot=slotOf(part.hash)
        if not anatomy[slot] then append(expected[slot]) end
    end
    for _,edit in ipairs(plan) do if not worn[edit.category] then append(edit.target) end end
    for _,part in ipairs(sample.rows) do if anatomy[slotOf(part.hash)] then append(part) end end
    if #ids>64 then return end
    local function current()return ped==PlayerPedId() and model==GetEntityModel(ped) end
    local function verify(wanted,timeout)
        local deadline,stable=GetGameTimer()+timeout
        repeat
            Wait(120)
            if not current() then return false end
            local rows,parts=reader.live(ped,model)
            if rows and #rows==#wanted.list and reader.equal(wanted.parts,parts) then
                if stable then reader.bridge(ped,model,rows) return true end
                stable=true
            else stable=nil end
        until GetGameTimer()>=deadline
        return false
    end
    if not current() then return false,'Character changed.' end
    if not SetPlayerOutfit(ids,variants) then
        reader.bridge(ped,model,sample.rows)
        return
    end
    reader.sample=nil
    if verify({list=ids,parts=expected},3500) then
        originalParts=originalParts or reportParts(sample.rows)
        for _,edit in ipairs(plan) do
            originals[edit.name]={category=edit.category,part=worn[edit.category] or {empty=true},
                added=edit.target.hash,variant=edit.target.variant}
        end
        if BMConfig.debug then print(('[BM] Verified whole outfit, %d pieces changed'):format(#plan)) end
        return true
    end
    if current() and SetPlayerOutfit(old,prior) and verify({list=old,parts=worn},4000) then
        if BMConfig.debug then print('[BM] Restored original outfit, using individual pieces') end
        return
    end
    return false,'Could not verify the outfit. Reload the preview.'
end


local function dressPieces(ped,preset,wear,styles)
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
    reader.ready(ped,model)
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
                return parts[to]==nil and matches(parts[from],{hash=oldTop.added,variant=oldTop.variant or 0x44E21C90})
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
        if not item or editSlot(item,hash)~=name or (item.sex~=0 and item.sex~=(preset.group=='Men' and 1 or 2)) then
            return false,'Choose a piece for this model.',true
        end
        local category=plannedSlot(hash,item)
        local switching=name=='top' and swap and category==swap.to
        if category==0 or anatomy[category] or worn[category]==false or (omitted[category] and not switching) or (not direct and not worn[category]) then
            return false,item.label..' has an ambiguous or unverified slot. Try another piece or preset.',true
        end
        if originals[name] and originals[name].category~=category and not switching then
            return false,'Reset the previous piece before switching clothing types.',true
        end
        local v=tonumber(item.uniformVariant or '',16) or variantFor(styles,category,hash)
        if not v and worn[category] and worn[category].hash==hash then v=worn[category].variant end
        if not add(category,{hash=hash,variant=v or 0x44E21C90},name,false) then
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
    local order={Bras=0,Briefs=0,Leggings=1,bottom=2,Shorts=2,Skirts=2,Dresses=2,Shoes=3,Badge=7,Tank=1,top=1,Shirts=2,Sweatshirts=3,Hoodies=4,Vests=5,outer=6,Hair=8,['Facial hair']=8,['Hair colour']=9,['Beard colour']=9}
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
    if not swap and warm.loadingRoster then
        local done,why=reader.whole(ped,model,worn,plan)
        if done~=nil then return done,why end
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
            if inEntry then SendNUIMessage({type='bmWearProgress',index=i,total=#plan,slot=edit.name}) end
            local ok,why=writePiece(ped,model,piece.hash,piece.variant,target.empty==true)
            if not ok then break end
            originals[edit.name]=originals[edit.name] or {category=category,part=before[category] or {empty=true}}
            if not edit.reset then originals[edit.name].added,originals[edit.name].variant=target.hash,target.variant end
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
        if inEntry then SendNUIMessage({type='bmWearProgress',index=i,total=#rest,slot=edit.name}) end
        local piece=target.empty and before[category] or target
        if target.empty and (not piece or piece.hash~=originals[edit.name].added) then
            return failed('The added piece changed. Removal cancelled.')
        end
        local ok,why=writePiece(ped,model,piece.hash,piece.variant,target.empty==true)
        if not ok then
            local msg=why=='disabled' and 'Clothing is disabled. Check outfit_edit, outfit_piece, outfit_body and outfit_sync in vimp.ini.'
                or 'Cannot change '..edit.name..' ('..tostring(why)..').'
            if i==1 and not next(sent) then return false,msg,true end
            -- A refused uniform write made no change to this slot. Earlier
            -- accepted pieces are tracked, so allow the previous look to replay.
            if not edit.reset and byHash[piece.hash] and byHash[piece.hash].uniform then
                lastAttempt=nil
                return false,msg
            end
            return failed(msg)
        end
        originals[edit.name]=originals[edit.name] or {category=category,part=before[category] or {empty=true}}
        if not edit.reset and not switching then originals[edit.name].added,originals[edit.name].variant=target.hash,target.variant end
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
        local probe
        if #plan==1 and not swap and not edit.reset and not outstanding and not next(omitted)
            and target.hash and before[category]~=false and (not before[category] or before[category].hash~=target.hash)
            and reader.active(ped,model) then probe={start=GetGameTimer()} end
        repeat
            Wait(100)
            if not current() then return false,'Character changed during the outfit update.' end
            if probe then
                local done
                after,done=reader.check(probe,category,target,before)
                if done then probe=nil end
            else after=captureSlots() end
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
        if not matches(after[category],target) then
            return failed(('Could not verify %s [%08X] in slot %08X.'):format(edit.name,piece.hash,category))
        end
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
        -- A clean single write already waited for the native snapshot. Keep
        -- the delayed settling pass for swaps, displaced layers and batches.
        if #plan>1 or swap or next(omitted) or outstanding then Wait(1100) end
        if not current() then return false,'Character changed during the outfit update.' end
        -- Outfit snapshots refresh asynchronously. Allow two more reads before rejecting any slot.
        local final
        local deadline=GetGameTimer()+2300
        repeat
            if not current() then return false,'Character changed during verification.' end
            final=captureSlots()
            local ready=not swap or final[swap.from]==nil
            for slot,target in pairs(targets) do
                if not matches(final[slot],target) then ready=false end
            end
            for slot,part in pairs(bodyBaseline) do
                if not matches(final[slot],part) then ready=false end
            end
            if ready then break end
            Wait(120)
        until GetGameTimer()>=deadline
        for slot,target in pairs(targets) do
            if not matches(final[slot],target) then return failed('The outfit did not stay on.') end
        end
        if swap and final[swap.from]~=nil then return failed('Previous top returned. Switch presets.') end
        for slot,part in pairs(bodyBaseline) do
            if not matches(final[slot],part) then return failed('The body changed.') end
        end
        if swap and wear.top then
            originals.top={category=swap.to,added=targets[swap.to].hash,variant=targets[swap.to].variant,base=baseline,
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
    if changes and BMConfig.debug then return true,'Applied. Check preview. Unreported unrelated items are listed in Part IDs.' end
    return true
end

-- Keep the model's original hash and variant in this client session only.
-- A saved outfit specifies which wardrobe slots to leave empty on its ped.
local hiddenLayers={}
local function layerKey(slot) return ('off:%08X'):format(slot) end

local function wearingNow()
    if type(GetPlayerOutfit)~='function' then return {} end
    local list,counts={},{}
    local rows
    if reader.useSnapshots and reader.useSnapshots() then
        local ok,live=pcall(GetPlayerOutfitNow)
        if ok and type(live)=='table' and #live>0 then rows=live end
    end
    for _,part in ipairs(rows or reader.outfit()) do
        local slot=wornSlot(part)
        local code=('%08X'):format(slot)
        local kind=BMConfig.removable[code]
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
    if not current() or not direct or not BMConfig.removable[('%08X'):format(slot)]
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
    [0xB7174333]='Base',[0x3F50F104]='Tank',[0x1B3E549C]='Base',
    [0xB82D0DBA]='Outer',[0x70D4BE6A]='Mid',[0x690FFEE0]='Mid',
    [0x4E347DC1]='Leggings',
    [0xE06D30CE]='Outer',[0x485EE834]='Outer',[0xAC641C9A]='Outer',
    [0x1D4C528A]='Bottoms',[0x917311A8]='Bottoms',[0xA0E3AB7F]='Bottoms',
    [0xD7C6BADD]='Footwear',[0x777EC6EF]='Footwear',
    [0xD49A5421]='Eyewear',[0xAA762282]='Eyewear'
}
for c in pairs(BMConfig.fullOutfitSlots) do nativeLayer[tonumber(c,16)]='Dress' end
-- Learn additional category pairs only from an actual switch within one
-- catalogue key. Never take off an unknown slot or merge unrelated keys.
local alternatives={}
local function prepareLayers(ped,model,pieces,off,preset)
    local desired,occupied={},{}
    local separates=pieces.Tank or pieces.top or pieces.Shirts or pieces.Hoodies or pieces.Sweatshirts
        or pieces.bottom or pieces.Shorts or pieces.Skirts
    local special=pieces.Dresses and byHash[tonumber(pieces.Dresses,16)]
    local one=special and special.group=='One-pieces'
    if special and (separates or (one and pieces.Vests)) then return false,'Conflicting outfit layers.' end
    for name,id in pairs(pieces) do
        local hash=type(id)=='string' and tonumber(id,16)
        local item=hash and byHash[hash]
        if item then
            local slot=plannedSlot(hash,item)
            if editSlot(item,hash)~=name or (item.sex~=0 and item.sex~=(preset.group=='Men' and 1 or 2)) then
                return false,item.label..' is unavailable for this model.'
            end
            if (name=='Bras' and slot~=0xA997270C) or (name=='Briefs' and slot~=0x768BC00A) then
                return false,item.label..' is unavailable in this underwear slot.'
            end
            if item.uniform and (not direct or slot~=tonumber(item.nativeSlot,16)) then
                return false,item.label..' is unavailable on this client.'
            end
            if slot==0 or anatomy[slot] or (cosmeticSlots[name] and slot~=cosmeticSlots[name]) then
                return false,('%s (%s) has an unsupported slot [%08X].'):format(item.label,id,slot)
            end
            if occupied[slot] then return false,occupied[slot]..' and '..item.label..' use the same game slot.' end
            occupied[slot]=item.label
            local layer=BMConfig.clothingLayer(item) or nativeLayer[slot] or alternatives[slot]
            if layer and desired[layer] then return false,'Choose one piece for the '..layer..' layer.' end
            local old=originals[name]
            if direct and not item.layer and old and old.category~=slot and not nativeLayer[slot] and
                not nativeLayer[old.category] and BMConfig.removalSlot(layerKey(slot)) and BMConfig.removalSlot(layerKey(old.category))
                and (not layer or layer==name) and (not alternatives[old.category] or alternatives[old.category]==name) then
                alternatives[old.category],alternatives[slot]=name,name
                layer=name
            end
            if layer then desired[layer]=slot end
        else
            return false,'Unknown wardrobe piece.'
        end
    end
    if not next(desired) or not direct then return true,nil,false end
    reader.ready(ped,model)
    local samePed=owner==ped and ownerModel==model
    local snapshot=captureSlots()
    local touched=false
    local layers={}
    for slot,layer in pairs(nativeLayer) do layers[slot]=layer end
    for slot,layer in pairs(alternatives) do layers[slot]=layer end
    for slot,layer in pairs(layers) do
        local destination=desired[layer]
        -- Hide incompatible preset garments as well as edited pieces. Keep
        -- underwear, jackets, footwear and accessories independent.
        if desired.Dress and layer~='Dress' and BMConfig.spans(one,layer,slot==0x485EE834 or slot==0xAC641C9A) then
            destination=desired.Dress
        elseif layer=='Dress' and (separates or (pieces.Vests and slot~=0xE067789F)) then
            destination=desired.Base or desired.Tank or desired.Mid or desired.Bottoms or desired.Outer
        end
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

local function dressClothes(ped,preset,wear,styles)
    local model=tonumber(preset.model)
    if owner~=ped or ownerModel~=model then
        hiddenLayers,alternatives={},{}
        dressPieces(ped,preset,{})
    end
    if not BMConfig.underwearRemovable then
        for _,key in ipairs({'Bras','Briefs'}) do
            if originals[key] and not (wear and wear[key]) then return false,'Underwear removal is disabled.',true end
        end
    end
    local pieces,off={},{}
    for key,id in pairs(wear or {}) do
        local slot=BMConfig.removalSlot(key)
        if slot and id=='off' then off[slot]=true
        else
            local hash=type(id)=='string' and tonumber(id,16)
            local item=hash and byHash[hash]
            if item and item.group=='Tattoos' then
                if key~=item.slot and key~='Tattoos' then return false,'Invalid tattoo choice.' end
                key=editSlot(item,hash)
                if pieces[key] then return false,'These tattoos share a game slot. Try another placement.' end
            end
            pieces[key]=id
        end
    end
    local ready,problem,touched=prepareLayers(ped,model,pieces,off,preset)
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
            SendNUIMessage({type='bmWearProgress',index=index,total=total,verb=verb,
                slot=BMConfig.removable[('%08X'):format(slot)]})
        end
    end
    local ok,why,unchanged,conflict=dressPieces(ped,preset,pieces,styles)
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
            local layers={Base={},Tank={},Mid={},Outer={},Dress={}}
            for slot,layer in pairs(nativeLayer) do if layers[layer] then layers[layer][layerKey(slot)]='off' end end
            return false,why,false,layers
        end
        return false,why,unchanged and not touched
    end
    -- Reset outgoing pieces before restoring defaults that may evict them.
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
    if next(off) then
        if not direct then return false,'Removing default layers requires individual clothing support.' end
        reader.ready(ped,model)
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

-- NPC hair can be part of the original model, outside the selectable catalogue.
-- Only these two native categories can ever be replayed from a saved snapshot.
local hairSlots={{'Hair',hairSlot},{'Hair colour',0x83BC550A}}
local function hairSnapshot(parts)
    local result={}
    for _,pair in ipairs(hairSlots) do
        local part=parts[pair[2]]
        if part then result[pair[1]]=('%08X%08X'):format(part.hash,part.variant or 0) end
    end
    return next(result) and result or nil
end

local function dress(ped,preset,wear,savedHair,styles,replay)
    if not direct or type(GetPlayerOutfit)~='function' then return dressClothes(ped,preset,wear,styles) end
    local model=tonumber(preset.model)
    reader.ready(ped,model)
    local function current() return PlayerPedId()==ped and GetEntityModel(ped)==model end
    if not current() then return false,'The character changed.' end
    local before=captureSlots()
    if next(wear or {}) or savedHair then
        local deadline=GetGameTimer()+2250
        repeat
            local ready=true
            for slot in pairs(anatomy) do if not before[slot] then ready=false break end end
            if ready then break end
            Wait(120)
            if not current() then return false,'Character changed while loading.' end
            before=captureSlots()
        until GetGameTimer()>=deadline
    end
    local natural=hairSnapshot(before) or {}
    for _,pair in ipairs(hairSlots) do
        local name=pair[1]
        if owner==ped and ownerModel==model and originals[name] then natural[name]=nil end
    end
    -- A saved optional badge may be unavailable after a client change.
    local badge=wear and type(wear.Badge)=='string' and byHash[tonumber(wear.Badge,16)]
    local skipBadge=badge and badge.slot=='Badge' and badge.uniform=='police'
        and slotOf(tonumber(wear.Badge,16))~=tonumber(badge.nativeSlot,16)
    if skipBadge then wear.Badge=nil end
    local ok,msg,unchanged,conflict=dressClothes(ped,preset,wear,styles)
    if not ok then return ok,msg,unchanged,conflict end
    local after=captureSlots()
    for _,pair in ipairs(hairSlots) do
        local name,slot=pair[1],pair[2]
        local encoded=(savedHair or {})[name] or natural[name]
        if not (wear and wear[name]) and type(encoded)=='string' and #encoded==16 and encoded:match('^%x+$')
            and after[slot]~=false and after[hatSlot]==nil and after[0x119F1244]==nil then
            local wanted={hash=tonumber(encoded:sub(1,8),16),variant=tonumber(encoded:sub(9),16)}
            if (not after[slot] or (savedHair and savedHair[name])) and not matches(after[slot],wanted) and slotOf(wanted.hash)==slot then
                -- Wait for a second snapshot before repairing a dropped default.
                if not after[slot] then Wait(1100) after=captureSlots() end
                if not current() then return false,'Character changed during hair restore.' end
                if not matches(after[slot],wanted) and after[slot]~=false and after[hatSlot]==nil and after[0x119F1244]==nil then
                    for key in pairs(anatomy) do
                        if not after[key] or not matches(after[key],before[key]) then return false,'Cannot verify the body for hair restore.' end
                    end
                    local previous=after
                    if not writePiece(ped,model,wanted.hash,wanted.variant,false) then return false,'Hair restore was refused.' end
                    local deadline=GetGameTimer()+10000
                    repeat
                        Wait(120)
                        if not current() then return false,'Character changed during hair restore.' end
                        after=captureSlots()
                        local blocked,other=differences(previous,after,slot,{})
                        if matches(after[slot],wanted) and #blocked==0 and #other==0 then break end
                    until GetGameTimer()>=deadline
                    local blocked,other=differences(previous,after,slot,{})
                    if not matches(after[slot],wanted) or #blocked>0 or #other>0 then return false,'Could not verify hair and outfit together.' end
                    omitted[slot]=nil
                end
            end
        end
    end
    -- Cosmetic swaps already passed per-piece verification. Keep the
    -- model's existing hair and outfit intact. Replay saved variants only
    -- when restoring a look, never force a rebuild for a beard or tint.
    if replay and not reader.hasNpc(wear) and BMConfig.clothingAfterEntry~='inventory' then
        local result,warning=restoreStyles(ped,model,styles,after)
        if not result then return false,warning end
        after,msg=result,warning or msg
    end
    -- An accessory can displace a previously confirmed piece. Verify the
    -- complete selection before the UI can autosave a partial uniform.
    for _,id in pairs(wear or {}) do
        local item=byHash[tonumber(id,16)]
        if item and item.uniform then
            local part=after[tonumber(item.nativeSlot,16)]
            if not matches(part,{hash=tonumber(id,16),variant=tonumber(item.uniformVariant,16)}) then
                lastAttempt=nil
                return false,'Could not verify '..item.label..' on this character.'
            end
        end
    end
    if skipBadge then msg=msg or 'Badge unavailable. Your other clothes are unchanged.' end
    return true,msg,nil,nil,hairSnapshot(after),readStyles(after)
end

-- Only copy a style read from a local story ped. Combat-style hashes for
-- AI behaviour do not identify a player's unarmed animation set.
local brawl={
    refs={Men={name='Jason',model='0xFBF1DAE41545B75D'},Women={name='Lucia',model='0x6B13B6B43F959856'}},
    styles={},voices={},unstable={},speech={},attempted={},serial=0
}
function brawl.reference(model)
    for group,ref in pairs(brawl.refs) do
        if model==tonumber(ref.model) then return group end
    end
end
function brawl.read(ped)
    local hash=GetPedBrawlingStyle(ped)
    if math.type(hash)=='integer' then return hash & 0xffffffff end
end

-- VI:MP beta.7 registers SET_AMBIENT_VOICE_NAME as an unnamed (ped, int) native.
function brawl.voice(ped)
    if not GetAmbientVoiceNameHash or not N_0x86d46eae7127a875 then return end
    local ok,value=pcall(GetAmbientVoiceNameHash,ped)
    if ok and math.type(value)=='integer' then return value & 0xffffffff end
end

function brawl.speechState(ped)
    local function read(fn)
        if not fn then return end
        local ok,v=pcall(fn,ped)
        if ok then return v end
    end
    return {ambient=read(IsAmbientSpeechDisabled),scripted=read(N_0xd7f9c3f341479e19),
        personality=read(GetPedInteractionPersonality)}
end

function brawl.syncSpeech(ped,group,retry)
    local ref=brawl.speech[group]
    if not ref then return end
    local state=brawl.speechState(ped)
    if not retry then
        print(('[bm_appearance] Speech %s disabled ambient=%s scripted=%s personality=%s reference=%s'):format(
            group,tostring(state.ambient),tostring(state.scripted),tostring(state.personality),tostring(ref.personality)))
        return
    end
    if ref.ambient==false and state.ambient==true and StopPedSpeaking then pcall(StopPedSpeaking,ped,false) end
    if ref.scripted==false and state.scripted==true and SetIsScriptedSpeechDisabled then
        pcall(SetIsScriptedSpeechDisabled,ped,false)
    end
    local id=ref.personality
    if math.type(id)=='integer' and id~=0 and id~=-1 and id~=0xffffffff and state.personality
        and state.personality~=id and SetPedInteractionPersonality then
        pcall(SetPedInteractionPersonality,ped,id)
    end
end

function brawl.capture(ped)
    if not GetPedBrawlingStyle or not SetPedBrawlingStyle or ped==0 or not DoesEntityExist(ped) then return end
    local group=brawl.reference(GetEntityModel(ped))
    if not group then return end
    if not brawl.speech[group] then brawl.speech[group]=brawl.speechState(ped) end
    if not brawl.voices[group] and not brawl.unstable[group] then
        local voice=brawl.voice(ped)
        if voice and voice~=0 and voice~=0xffffffff then
            -- Some clients return a different value even with no intervening write.
            -- Never pass a transient value to the setter.
            if brawl.voice(ped)~=voice or brawl.voice(ped)~=voice then
                brawl.unstable[group]=true
                print('[bm_appearance] Voice unstable on '..brawl.refs[group].name..', keeping NPC voice')
            else
                brawl.voices[group]=voice
                BMStores.trace(('[bm_appearance] Voice captured %s %08X'):format(brawl.refs[group].name,voice))
            end
        end
    end
    if brawl.styles[group] then return end
    local ok,hash=pcall(brawl.read,ped)
    if not ok or not hash or hash==0 or hash==0xffffffff or hash==0x802C604D then return end
    brawl.styles[group]=hash
    BMStores.trace(('[bm_appearance] Brawl captured %s %08X'):format(brawl.refs[group].name,hash))
end

function brawl.apply()
    brawl.serial=brawl.serial+1
    local serial=brawl.serial
    local ped=PlayerPedId()
    if inEntry or not currentLook or ped==0 or not DoesEntityExist(ped) then return end
    local preset=BMConfig.find(BMConfig.presets,currentLook.bm_ped)
    local model=GetEntityModel(ped)
    if not preset or model~=tonumber(preset.model) or brawl.reference(model) or not IsPedHuman(ped) then return end
    local group=IsPedMale(ped) and 'Men' or 'Women'
    if group~=preset.group then
        print('[bm_appearance] Brawl skipped, model disagrees with catalogue group for '..preset.id)
        return
    end
    local name=brawl.refs[group].name
    local hash=brawl.styles[group]
    local voice=brawl.voices[group]
    if not voice then print('[bm_appearance] Voice unavailable for '..name) end
    if not hash and not voice then
        print('[bm_appearance] Brawl skipped, no matching style for '..group)
        return
    end
    local function check(retry)
        if serial~=brawl.serial or inEntry or PlayerPedId()~=ped or not DoesEntityExist(ped)
            or GetEntityModel(ped)~=model or IsEntityDead(ped) or IsPedMale(ped)~=(group=='Men') then return end
        brawl.syncSpeech(ped,group,retry)
        if voice then
            local actual=brawl.voice(ped)
            if retry and actual and actual~=voice and brawl.voice(ped)~=actual then
                brawl.voices[group],brawl.unstable[group],voice=nil,true,nil
                print('[bm_appearance] Voice unstable on NPC, keeping default voice')
            elseif retry and actual and actual~=voice then
                local ok,err=pcall(N_0x86d46eae7127a875,ped,voice)
                if not ok then print('[bm_appearance] Voice setter failed',err)
                else
                    print(('[bm_appearance] Voice %s before=%08X immediate=%s expected=%08X'):format(
                        name,actual,("%08X"):format(brawl.voice(ped) or 0),voice))
                end
            elseif not retry then
                print(('[bm_appearance] Voice %s %08X on %s, readback %s'):format(
                    name,voice,preset.id,actual and ('%08X'):format(actual) or 'unavailable'))
            end
        end
        if not hash then return end
        local value=brawl.read(ped)
        if value~=hash and retry then
            SetPedBrawlingStyle(ped,hash)
            value=brawl.read(ped)
        end
        if not retry then
            print(('[bm_appearance] Brawl %s %08X on %s, readback %s'):format(
                name,hash,preset.id,value and ('%08X'):format(value) or 'unavailable'))
        end
    end
    check(true)
    SetTimeout(500,function()
        local ok,err=pcall(check,true)
        if not ok then print('[bm_appearance] Brawl retry failed',err) end
    end)
    SetTimeout(1200,function()
        local ok,err=pcall(check,false)
        if not ok then print('[bm_appearance] Brawl verification failed',err) end
    end)
end

function brawl.refresh()
    local ok,err=pcall(brawl.apply)
    if not ok then print('[bm_appearance] Brawl unavailable',err) end
end

local function applyPed(preset)
    local ped = PlayerPedId()
    local deadline = GetGameTimer() + 7500
    while (ped == 0 or not DoesEntityExist(ped)) and GetGameTimer() < deadline do
        Wait(50)
        ped = PlayerPedId()
    end
    if ped == 0 or not DoesEntityExist(ped) then return nil, 'The game world is still loading. Try again.' end
    if inEntry and not leaveVehicle(ped) then return nil, 'The game could not move you out of the vehicle. Try again.' end
    brawl.capture(ped)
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
        reader.reset(ped,model)
        reader.sample=nil
        changedAt=GetGameTimer()
    end
    if inEntry then hold(ped) end
    if pedMenu and pedMenu.ped~=ped then
        pedMenu.ped=ped
        SetEntityCoordsNoOffset(ped,pedMenu.position,false,false,false,-1.0)
        SetEntityHeading(ped,pedMenu.heading)
    end
    return ped
end

-- Only sample during a covered, private preview. Never replace a live
-- player's model for a lookup during /pedmenu, respawn or a clothing edit.
function brawl.prepare(preset)
    local group=preset.group
    local ref=brawl.refs[group]
    if not ref or brawl.styles[group] or brawl.attempted[group] or not inEntry or pedMenu
        or not GetPedBrawlingStyle or not SetPedBrawlingStyle or not SetPlayerModel then return end
    local old=PlayerPedId()
    if old==0 or not DoesEntityExist(old) or IsEntityDead(old) or IsPedInAnyVehicle(old,false,false,false)
        or not IsModelAPed(preset.model) then return end
    brawl.capture(old)
    if brawl.styles[group] then return end
    brawl.attempted[group]=true
    local source=applyPed(ref)
    if source then
        for attempt=1,5 do
            if PlayerPedId()~=source or not DoesEntityExist(source) then break end
            brawl.capture(source)
            if brawl.styles[group] and (brawl.voices[group] or brawl.unstable[group] or not GetAmbientVoiceNameHash
                or not N_0x86d46eae7127a875) then break end
            Wait(50)
        end
    end
    if not brawl.styles[group] then
        print('[bm_appearance] Brawl '..ref.name..' reference unavailable, leaving NPC style unchanged')
    end
end

local calibration, lastFrame, horizontalScale
local lostFrames=0
local pendingPose, poseFrames = nil, 0
local function screenPoint(x,y,z)
    if not Citizen or not Citizen.PointerValueFloat or not Citizen.InvokeNative then return end
    local ok,on,sx,sy=pcall(Citizen.InvokeNative,0x3374F13934AF2850,
        vector3(x,y,z),Citizen.PointerValueFloat(),Citizen.PointerValueFloat())
    if ok and on and type(sx)=='number' and type(sy)=='number' and sx>0 and sx<1 and sy>0 and sy<1 then
        return sx,sy
    end
end

-- Sample the rendered camera after the engine has accepted the new pose.
-- Measure both axes so letterboxing and the client's FOV convention are covered.
local function lensMatches(c)
    if not GetFinalRenderedCamCoord then return nil end
    local lens=GetFinalRenderedCamCoord()
    if not lens then return nil end
    return math.abs(lens.x-c.tx-c.x*c.distance)+math.abs(lens.y-c.ty-c.y*c.distance)
        +math.abs(lens.z-c.tz)<.12
end
local function refineView(ped)
    local c=calibration
    if not c then return end
    c.wait=c.wait-1
    if c.wait>0 then return end
    c.wait=2
    c.tries=c.tries-1
    if c.tries<=0 then
        calibration=nil
        if c.fallback and not c.corrected then
            local p=c.fallback
            c.tx,c.ty=p.x,p.y
            SetCamCoord(camera,vector3(p.x+c.x*c.distance,p.y+c.y*c.distance,c.tz),false)
            PointCamAtCoord(camera,vector3(p.x,p.y,c.tz))
            posePreview(ped,false)
        end
        print(('[bm_appearance] Camera %s projection unavailable, target %.3f %.3f, lens %s'):format(
            framing,centreX,centreY,tostring(lensMatches(c))))
        return
    end
    if lensMatches(c)==false then return end
    local at=GetEntityCoords(ped,false)
    local z=at.z+frames[framing].height
    local sx,sy=screenPoint(at.x,at.y,z)
    if not sx then return end
    if math.abs(sx-centreX)<.009 and math.abs(sy-centreY)<.012 then
        calibration=nil
        if c.report then
            print(('[bm_appearance] Camera %s target %.3f %.3f measured %.3f %.3f'):format(
                framing,centreX,centreY,sx,sy))
        end
        return
    end
    if c.corrected then return end
    -- Reject a stale projection from the previous view before translating.
    local ax,ay=screenPoint(c.tx,c.ty,c.tz)
    if not ax or math.abs(ax-.5)>.025 or math.abs(ay-.5)>.025 then return end
    local step=c.distance*.06
    local side=screenPoint(at.x+c.y*step,at.y-c.x*step,z)
    local _,up=screenPoint(at.x,at.y,z+step)
    if not side or not up or math.abs(side-sx)<.008 or math.abs(up-sy)<.012 then return end
    local scale=-step/((side-sx)*c.distance*c.span*aspect)
    if math.abs(scale)>.45 and math.abs(scale)<2 then horizontalScale=scale end
    local dx=(sx-centreX)*step/(side-sx)
    local dz=(sy-centreY)*step/(up-sy)
    if math.abs(dx)>c.distance*1.4 or math.abs(dz)>c.distance*.7 then return end
    -- Never feed the previous rendered frame back into a second correction.
    c.corrected,c.wait=true,3
    c.tx,c.ty,c.tz=c.tx+c.y*dx,c.ty-c.x*dx,c.tz+dz
    SetCamCoord(camera,vector3(c.tx+c.x*c.distance,c.ty+c.y*c.distance,c.tz),false)
    PointCamAtCoord(camera,vector3(c.tx,c.ty,c.tz))
    posePreview(ped,false)
end

framePreview=function(refresh,room)
    local ped = PlayerPedId()
    if not room and (ped == 0 or not DoesEntityExist(ped)) then return false end
    local newCamera=not camera or not DoesCamExist(camera)
    if newCamera then refresh=false end
    local site=room or (previewSite and previewSite.wall and previewSite)
    local at=site and vector3(site.x,site.y,site.z) or GetEntityCoords(ped,false)
    -- Keep the lens facing the original pose across turns and model swaps.
    local forward=viewForward
    if not forward and (pedMenu or previewSite) then
        local angle=(pedMenu or previewSite).heading+math.rad(pedMenu and pedMenu.orbit or (previewSite and previewSite.wall and warm.orbit) or 0)
        forward={x=-math.sin(angle),y=math.cos(angle)}
    end
    if not forward then
        local v=GetEntityForwardVector(ped)
        local length=math.sqrt(v.x^2+v.y^2)
        if length<.001 then
            local heading=GetEntityHeading(ped)
            forward={x=-math.sin(heading),y=math.cos(heading)}
        else
            forward={x=v.x/length,y=v.y/length}
        end
    end
    local samePed=not newCamera and viewPed==ped and viewForward and anchor
    if not samePed then
        lostFrames,poseFrames,pendingPose=0,0,nil
    elseif refresh then
        local matches=lensMatches(appliedLens)
        if matches==false or (matches==nil and (not IsCamActive(camera) or (IsCamRendering and not IsCamRendering(camera)))) then
            lostFrames=lostFrames+1
            if lostFrames==5 or lostFrames==20 then
                local c=appliedLens
                SetCamCoord(camera,vector3(c.tx+c.x*c.distance,c.ty+c.y*c.distance,c.tz),false)
                PointCamAtCoord(camera,vector3(c.tx,c.ty,c.tz))
                SetCamActive(camera,true)
                RenderScriptCams(true,false,0,true,false,0)
            elseif lostFrames==45 then
                print(('[bm_appearance] Camera %s lost rendered view, active %s'):format(framing,tostring(IsCamActive(camera))))
                SendNUIMessage({type='creatorHint',message='Preview camera lost. Select Reset view to reconnect.'})
            end
            return true
        end
        lostFrames=0
    end
    -- Only follow a new pose once it settles. Idle animation and a one-frame
    -- heading reversal must not move the camera around a frozen character.
    if samePed then
        local moved=math.abs(at.x-anchor.x)+math.abs(at.y-anchor.y)+math.abs(at.z-anchor.z)>.075
        if moved then
            if not pendingPose or math.abs(at.x-pendingPose.x)+math.abs(at.y-pendingPose.y)+math.abs(at.z-pendingPose.z)>.05 then
                pendingPose=at
                poseFrames=0
            end
            if refresh then poseFrames=poseFrames+1 end
        else
            pendingPose,poseFrames=nil,0
        end
        if poseFrames<6 then
            local f=lastFrame
            if refresh or (f and f.zoom==zoom and f.frame==framing
                and math.abs(f.x-centreX)<.001 and math.abs(f.y-centreY)<.001
                and f.aspect==aspect and f.h==freeHeight and f.w==freeWidth) then
                if refresh and not pendingPose then refineView(ped) end
                return true
            end
            at,forward=anchor,viewForward
        else
            pendingPose,poseFrames=nil,0
        end
    end
    local changedView=not samePed or not lastFrame or lastFrame.frame~=framing
    anchor,viewPed,viewForward=at,ped,forward
    lastFrame={zoom=zoom,frame=framing,x=centreX,y=centreY,aspect=aspect,h=freeHeight,w=freeWidth}
    local x,y=forward.x,forward.y
    local frame = frames[framing]
    -- Translate lens and aim together along the camera's right/up axes.
    -- This keeps the ped upright at the same projected centre during rotation.
    local fov=42.0
    local span=2*math.tan(math.rad(fov/2))
    local base=frame.distance*(2*math.tan(math.rad(21)))/span
    local distance=math.max(base,base*0.83/freeHeight,
        (framing=='face' and 0.42 or 0.9)/(span*freeWidth*aspect))/zoom
    -- The roster's shorter viewport used to push the lens through the studio wall.
    -- Keep the projected height by changing FOV instead of backing out of the room.
    local group=site and site.wall and warm.orbit==0 and warm.middle
    if group then
        -- Use the clear width beside the drawer, allowing for shoulders and the end-slot pan.
        local width=math.min(freeWidth,.68)
        distance=math.max(distance,2*(group.radius*1.24+.38)/(width*aspect*span))
    elseif previewSite and previewSite.fixed and not pedMenu and distance>2.55 then
        local height=distance*span
        distance=2.55
        fov=math.min(78,math.deg(2*math.atan(height/(2*distance))))
        span=2*math.tan(math.rad(fov/2))
    end
    -- In the two covered views, measure the actual screen axes from a
    -- centred lens first. Later views reuse the measured horizontal scale.
    local measure=not site and not warm.loadingRoster and not samePed and not pedMenu and Citizen and Citizen.PointerValueFloat
    local shift=(centreX-0.5)*span*distance*aspect
    if not samePed then horizontalScale=nil end
    shift=shift*(horizontalScale or 1)
    local tx,ty=at.x+y*shift,at.y-x*shift
    -- The UI supplies the selected tile centre. Keep the full wall-slot offset.
    local tz=at.z+frame.height+(centreY-0.5)*span*distance
    calibration={fov=fov,x=x,y=y,span=span,distance=distance,tx=tx,ty=ty,tz=tz,wait=3,tries=15,report=changedView}
    if measure then
        -- The predicted offset is the fallback when the projection native is unavailable.
        calibration.fallback={x=tx,y=ty}
        tx,ty=at.x,at.y
        calibration.tx,calibration.ty=tx,ty
    end
    local lens=vector3(tx+x*distance,ty+y*distance,tz)
    if newCamera then
        local created
        if CreateCameraWithParams then
            created=CreateCameraWithParams(0x019286A9,lens,vector3(0,0,math.atan(x,-y)),fov,false,2)
        end
        if not created or created==0 or not DoesCamExist(created) then
            created=CreateCamera('DEFAULT_SCRIPTED_CAMERA',false)
        end
        if not created or created==0 or not DoesCamExist(created) then return false end
        camera=created
    end
    appliedLens,lostFrames=calibration,0
    -- Wall slots have fixed world targets. Projecting PlayerPedId after a pan
    -- would drag the lens back to the character owning the player handle.
    if site and site.wall then calibration=nil end
    if warm.previous then return true end
    SetCamCoord(camera,lens,false)
    SetCamFov(camera,fov)
    PointCamAtCoord(camera,vector3(tx,ty,tz))
    if not room then posePreview(ped,false) end
    if changedView then
        SetCamActive(camera, true)
        RenderScriptCams(true, false, 0, true, false, 0)
    end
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
            BMStores.trace('[bm_appearance] World ready, opening character selection')
            return true
        end
    else
        stableAt = nil
    end
    if settled and collision and loading then
        loadingSince = loadingSince or now
        if not requestedClose and now - loadingSince >= 20000 then
            requestedClose = true
            print('[bm_appearance] Initial collision ready but loading screen still active, requesting close once')
            ShutdownLoadingScreen()
        end
    else
        loadingSince = nil
    end
    if not lastLog or now - lastLog >= 10000 then
        lastLog = now
        print(('[bm_appearance] Waiting for world resources=%d ped=%s collision=%s loading=%s fadedIn=%s'):format(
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
-- Stand-ins are local CreatePed entities only. Never pass one to player outfit or ownership code.
warm.extras={}
function warm.removeExtra(key)
    local item=warm.extras[key]
    warm.extras[key]=nil
    if item and item.ped and item.ped~=PlayerPedId() and DoesEntityExist(item.ped) then
        pcall(DeletePed,item.ped)
    end
end
function warm.clearWall()
    for key in pairs(warm.extras) do warm.removeExtra(key) end
    warm.previous,warm.owner,warm.signature,warm.middle=nil,nil,nil,nil
end
function warm.wallSite(i)
    local s=BMConfig.selector
    local d=(1-i)*(s.spacing or 1.15)
    return {wall=true,fixed=true,exact=true,heading=s.heading,scenario=s.scenario,
        x=s.x+d*math.cos(s.heading),y=s.y+d*math.sin(s.heading),z=s.z}
end
function warm.layoutKey(data)
    local keys={}
    for i,r in ipairs(data.lineup or {}) do keys[i]=r.key end
    return table.concat(keys,'|')
end
function warm.arrange(data)
    local list=type(data.lineup)=='table' and data.lineup or {}
    local total=math.min(#list,tonumber(BMConfig.maxCharacters) or 5,32)
    local selected,others=nil,{}
    for i=1,total do
        local r=list[i]
        if type(r)=='table' and type(r.key)=='string' then
            local site=warm.wallSite(i)
            if r.key==data.wallKey then selected=site
            else
                local preset=BMConfig.find(BMConfig.presets,r.preset)
                if preset then others[r.key]={site=site,model=preset.model,body=r.body} end
            end
        end
    end
    for k,v in pairs(warm.extras) do
        local nextItem=others[k]
        if not nextItem or nextItem.site.y~=v.site.y or (v.ped and not DoesEntityExist(v.ped)) then warm.removeExtra(k) end
    end
    warm.owner={key=data.wallKey,site=selected or warm.wallSite(1)}
    warm.signature=warm.layoutKey(data)
    warm.middle=total>1 and warm.wallSite((total+1)/2) or nil
    if warm.middle then warm.middle.radius=(total-1)*(BMConfig.selector.spacing or 1.15)/2 end
    return warm.owner.site,others
end
-- Match VI:MP's remote ped setup. CreatePed may return a hidden or alpha-zero ped.
function warm.showExtra(item)
    local ped=item and item.ped
    if not ped or ped==PlayerPedId() or not DoesEntityExist(ped) then return false end
    if SetEntityVisible then pcall(SetEntityVisible,ped,true) end
    if SetEntityAlpha then pcall(SetEntityAlpha,ped,255,false) end
    return not warm.visibilityWarning(ped)
end
function warm.populate(others)
    if CreatePed and DeletePed then
        for key,item in pairs(others) do
            if not warm.extras[key] then
                warm.extras[key]=item
                CreateThread(function()
                    if warm.extras[key]~=item then return end
                    local s=item.site
                    local ok,ped=pcall(CreatePed,4,item.model,s.x,s.y,s.z,s.heading,false,false)
                    if not ok or not ped or ped==0 or ped==PlayerPedId() then
                        if warm.extras[key]==item then warm.extras[key]=nil end
                        return
                    end
                    if warm.extras[key]~=item then pcall(DeletePed,ped) return end
                    item.ped=ped
                    warm.showExtra(item)
                    local ready=pcall(function()
                        FreezeEntityPosition(ped,true)
                        pcall(SetEntityInvincible,ped,true)
                        if SetBlockingOfNonTemporaryEvents then pcall(SetBlockingOfNonTemporaryEvents,ped,true) end
                        if SetPedCanRagdoll then pcall(SetPedCanRagdoll,ped,false) end
                        SetEntityCoordsNoOffset(ped,vector3(s.x,s.y,s.z),false,false,false,-1.0)
                        SetEntityHeading(ped,s.heading)
                        shape(ped,item.body or {})
                        if s.scenario and TaskStartScenarioInPlaceHash then
                            pcall(TaskStartScenarioInPlaceHash,ped,s.scenario,-1,true,false,0,false)
                        end
                        warm.showExtra(item)
                    end)
                    if not ready and warm.extras[key]==item then warm.removeExtra(key) end
                end)
            end
        end
    end
    local untilMs=GetGameTimer()+5000
    while opened and inEntry and GetGameTimer()<untilMs do
        local pending=false
        for _,item in pairs(warm.extras) do if not item.ped then pending=true break end end
        if not pending then break end
        Wait(25)
    end
end
function warm.pan()
    local a,b=warm.previous,appliedLens
    warm.previous=nil
    if not a or not b or a==b then return end
    local duration=math.min(1200,BMConfig.selector.panMs or 480)
    local start=GetGameTimer()
    while duration>0 and camera and opened and inEntry do
        local t=math.min(1,math.max(0,(GetGameTimer()-start)/duration))
        local f=t*t*(3-2*t)
        local function blend(x,y) return x+(y-x)*f end
        local tx,ty,tz=blend(a.tx,b.tx),blend(a.ty,b.ty),blend(a.tz,b.tz)
        SetCamCoord(camera,vector3(tx+blend(a.x*a.distance,b.x*b.distance),ty+blend(a.y*a.distance,b.y*b.distance),tz),false)
        PointCamAtCoord(camera,vector3(tx,ty,tz))
        SetCamFov(camera,blend(a.fov or 42,b.fov or 42))
        if t>=1 then break end
        Wait(0)
    end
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
RegisterNetEvent('bm_appearance:body',function(id,values)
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
local ratings = {fits=true, missing=true, clips=true, unsure=true}
local function readNotes(key)
    local ok, value = pcall(function() return json.decode(GetResourceKvpString(key) or '{}') end)
    if ok and type(value)=='table' then return value end
    return {}
end
RegisterNUICallback('wardrobeNotes', function(data, reply)
    if not inEntry or type(data)~='table' then return reply({ok=false}) end
    if data.op=='read' then
        return reply({ok=true,build=wardrobeBuild,reviews=readNotes(noteKey)})
    end
    local id=data.id
    local item=type(id)=='string' and #id==8 and byHash[tonumber(id,16)]
    if not item or item.id~=id then return reply({ok=false}) end
    local key,field,value
    if BMConfig.debug and data.op=='rate' and (ratings[data.value] or data.value=='clear') then
        local preset=BMConfig.find(BMConfig.presets,data.preset)
        if not preset then return reply({ok=false}) end
        local sex=preset.group=='Men' and 1 or 2
        if item.sex~=0 and item.sex~=sex then return reply({ok=false}) end
        -- Local fit notes refer to the catalogue colourway, not a private saved outfit.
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
            for index, preset in ipairs(BMConfig.presets) do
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

-- A local UI preference shared by this player's character slots.
do
    local key='bm_appearance.language.v1'
    local supported={auto=true,en=true,es=true,fr=true,de=true,['pt-BR']=true}
    RegisterNUICallback('creatorLanguage',function(data,reply)
        local launcher=''
        if type(GetPlayerLanguage)=='function' then
            local ok,value=pcall(GetPlayerLanguage)
            if ok and type(value)=='string' then launcher=value end
        end
        local function read()
            if type(GetResourceKvpString)=='function' then
                local ok,v=pcall(GetResourceKvpString,key)
                if ok and supported[v] then return v end
            end
            return 'auto'
        end
        local requested=type(data)=='table' and data.choice
        if requested~=nil then
            if not supported[requested] or type(SetResourceKvp)~='function' or
                not pcall(SetResourceKvp,key,requested) or read()~=requested then
                return reply({ok=false})
            end
        end
        reply({ok=true,choice=read(),launcher=launcher})
    end)
end

RegisterNUICallback('characterInterface', function(data, reply)
    if type(data) ~= 'table' or data.version ~= 2 then return reply({ok = false}) end
    if not inEntry then return reply({ok = true, entered = true}) end
    if not opened and PlayerPedId()~=0 then warm.request() end
    if not opened and not selectorReady() then
        -- Validate NPC models during the final stable-world grace period.
        if stableAt then catalogueReady() end
        return reply({ok=true, waiting=true})
    end
    if not catalogueReady() then return reply({ok=true, waiting=true}) end
    if not BMConfig.selector then pcall(warm.room) end
    brawl.capture(PlayerPedId())
    focus(true)
    bodyReady=probeBody()
    reply({ok = true, settings={debug=BMConfig.debug,maxCharacters=BMConfig.maxCharacters,accent=BMConfig.accent,background=BMConfig.background,
        serverLogo=BMConfig.serverLogo,serverName=BMConfig.serverName,spawnSelector=BMConfig.spawnSelector,combinedSelector=BMConfig.combinedSelector,lastLocation=BMConfig.lastLocation,allowReEdit=BMConfig.allowReEdit,
        showDescription=BMConfig.showDescription,categories=BMConfig.categories}, notesEnabled=type(GetResourceKvpString)=='function' and type(SetResourceKvp)=='function', bodyReady=bodyReady, bodyMode=bodyMode, underwearRemovable=BMConfig.underwearRemovable, fastLoad=BMOutfit and BMOutfit.enabled() and BMConfig.fastLoad==true and type(GetPlayerOutfitNow)=='function' and type(SetPlayerOutfit)=='function', wardrobe=wardrobe, savedPieces=BMConfig.npcPieces, wardrobeError=wardrobeError, presets = BMConfig.presets, spawns = BMConfig.spawns})
end)

-- External wardrobes own garments after the initial stage. Do not pass
-- inventory items through dressClothes, including its remembered resets.
local function appearanceApplied(reason)
    if selectedCitizen and activeTicket and not inEntry then
        BMConfig.inAppearanceCallback=true
        TriggerEvent('bm_appearance:appearanceApplied',selectedCitizen,reason)
        BMConfig.inAppearanceCallback=nil
    end
end
-- A bucket refresh requests a visual inventory sync without rebuilding the model.
-- The ticket rejects delayed notifications from a prior character session.
RegisterNetEvent('bm_appearance:inventoryRefresh',function(ticket,citizen,reason)
    if not activeTicket or ticket~=activeTicket or citizen~=selectedCitizen or inEntry or restoring then return end
    if reason=='refresh' or (reason=='bucket' and BMConfig.refreshInventoryOnBucket) then
        appearanceApplied(reason)
    end
end)

function reader.hasNpc(wear)
    for _,id in pairs(wear or {}) do
        if BMConfig.npcPieces and BMConfig.npcPieces[id] then return true end
    end
    return false
end

function reader.restoreSavedLook(ped,preset,wear,hair,styles,valid)
    if not reader.hasNpc(wear) then return dress(ped,preset,wear,hair,styles,true) end
    local model=tonumber(preset.model)
    local function current()
        return PlayerPedId()==ped and GetEntityModel(ped)==model and (not valid or valid())
    end
    -- Invalidate the editor reset baseline. It may belong to a preset outfit or another character.
    owner,ownerModel=nil,nil
    reader.sample,reader.untilTime=nil,nil
    reader.ready(ped,model)
    if not current() then return false,'Character changed.' end
    if not direct then return true,'Clothing support unavailable. Your saved outfit is unchanged.' end
    local ok,result,reason=pcall(BMStores.restoreTravelLook,{
        current=current,body=anatomy,live=reader.live,bridge=reader.bridge,slot=plannedSlot,
        variant=variantFor,write=applyItem,catalogue=byHash,matches=matches,hairSlots=hairSlots
    },ped,preset,wear,styles,hair)
    if not current() then return false,'Character changed.' end
    if not ok then
        print('[BM3] Saved outfit deferred: '..tostring(result))
        return true,'Clothing could not finish loading. Your saved outfit is unchanged.'
    end
    return result,reason
end

if BMOutfit then
    BMOutfit.reader,BMOutfit.catalogue=reader,byHash
    BMOutfit.layers,BMOutfit.pairs,BMOutfit.slot=nativeLayer,pairedTop,plannedSlot
    BMOutfit.hair,BMOutfit.styles,BMOutfit.index=hairSnapshot,readStyles,slots
end
function reader.useSnapshots()
    return BMOutfit and BMOutfit.enabled() and BMConfig.fastLoad==true and GetPlayerOutfitNow and SetPlayerOutfit
end
function reader.resetEdit()
    owner,ownerModel,originalParts,lastAttempt=nil,nil,nil,nil
    originals,omitted,hiddenLayers,alternatives,bodyBaseline={},{},{},{},{}
    outstanding,changes,hairHat,reader.sample=nil,nil,nil,nil
end
function reader.loadLook(ped,preset,data,valid)
    if reader.useSnapshots() then
        reader.resetEdit()
        local ok,o=pcall(BMOutfit.replay,ped,preset,data,valid)
        if ok and o then
            changedAt=nil
            return true,nil,o
        end
        if not ok then print('[BM3] Snapshot unavailable, falling back') end
        if PlayerPedId()~=ped or GetEntityModel(ped)~=tonumber(preset.model) or (valid and not valid()) then
            return false,'Character changed.'
        end
    end
    return reader.restoreSavedLook(ped,preset,data.wear,data.hair or nil,data.styles or nil,valid)
end
function reader.sceneLook(ped,preset,data,loading,sameModel)
    local fast=reader.useSnapshots()
    local start=loading or data.reposition or not sameModel
    if start then BMOutfit.clear() end
    if fast and start then reader.resetEdit() end
    if fast and not start then
        local ok,msg,unchanged,layers,hair,styles=BMOutfit.edit(ped,preset,data)
        if ok~=nil then return ok,msg,unchanged,layers,hair,styles end
        reader.resetEdit()
    end
    local ok,msg,snapshot,unchanged,layers,hair,styles
    if fast and data.reloadModel and not sameModel and not loading and not pedMenu then
        reader.ready(ped,tonumber(preset.model))
        local fresh=BMOutfit.capture(ped,preset.model)
        if not fresh then return false,'Could not read the fresh model. Reopen character selection.' end
        BMOutfit.begin(ped,preset,{wear={}},fresh)
        -- Use the new model's anatomy. Only restore selected garments.
        return BMOutfit.edit(ped,preset,data)
    elseif loading or fast then
        ok,msg,snapshot=reader.loadLook(ped,preset,data)
    else
        ok,msg,unchanged,layers,hair,styles=dress(ped,preset,data.wear,data.hair or nil,data.styles or nil,data.reposition or data.restoreStyles)
    end
    if ok and ((fast and not loading) or (data.action=='stage' and not data.outfit and not msg)) then
        snapshot=snapshot or BMOutfit.capture(ped,preset.model)
        if data.action=='stage' then
            BMOutfit.staged={ticket=data.ticket,outfit=snapshot}
        else
            local capturedHair,capturedStyles=BMOutfit.begin(ped,preset,data,snapshot)
            hair,styles=capturedHair or hair,capturedStyles or styles
        end
    end
    if fast and data.action=='stage' then
        local target=BMOutfit.validate(data.outfit,preset.model,data.wear,data.styles) or snapshot
        BMOutfit.entryComponents={ticket=data.ticket,seen=BMOutfit.stageComponents(target)}
    end
    return ok,msg,unchanged,layers,hair,styles
end
local function restoreAppearance(ped,preset)
    local look=currentLook
    if BMConfig.clothingAfterEntry~='external' and BMConfig.clothingAfterEntry~='inventory' then
        local ok,done,msg=pcall(reader.loadLook,ped,preset,look,function()return activeTicket and currentLook==look end)
        if reader.useSnapshots() and (not ok or not done) and activeTicket and currentLook==look
            and PlayerPedId()==ped and GetEntityModel(ped)==tonumber(preset.model) then
            print('[BM3] Respawn clothing deferred: '..tostring(ok and msg or done))
            return true
        end
        if not ok then return false,'Could not restore appearance.' end
        return done,msg
    end
    owner,ownerModel=nil,nil
    if not direct or type(GetPlayerOutfit)~='function' then return true end
    local model=tonumber(preset.model)
    local cosmetics={'Hair','Hair colour','Facial hair','Beard colour','Brows','Chest hair','Makeup','Nails','Tattoos'}
    reader.ready(ped,model)
    local function current()
        return currentLook==look and activeTicket and PlayerPedId()==ped and GetEntityModel(ped)==model
    end
    for name in pairs(look.wear or {}) do if name:match('^ink:') then cosmetics[#cosmetics+1]=name end end
    for i,name in ipairs(cosmetics) do
        if not current() then return false,'Character changed.' end
        local id=(look.wear or {})[name]
        local hash=type(id)=='string' and tonumber(id,16)
        local slot,variant
        if hash and byHash[hash] and byHash[hash].slot==name then
            slot=slotOf(hash)
            variant=variantFor(look.styles,slot,hash) or 0
        elseif i<=2 then
            local saved=(look.hair or {})[name]
            if type(saved)=='string' and #saved==16 and saved:match('^%x+$') then
                hash=tonumber(saved:sub(1,8),16)
                variant=tonumber(saved:sub(9),16)
                if slotOf(hash)==hairSlots[i][2] then slot=hairSlots[i][2] end
            end
        end
        if slot and slot~=0 and not anatomy[slot] and not BMConfig.removalSlot(('off:%08X'):format(slot)) then
            local parts=captureSlots()
            local part={hash=hash,variant=variant}
            if parts[slot]~=false and not matches(parts[slot],part) and
                not (i<=2 and (parts[hatSlot] or parts[0x119F1244])) then
                if writePiece(ped,model,hash,variant,false) then
                    local untilTime=GetGameTimer()+8500
                    repeat
                        Wait(150)
                        if not current() then return false,'Character changed.' end
                    until matches(captureSlots()[slot],part) or GetGameTimer()>=untilTime
                end
            end
        end
    end
    return true
end
local function finishPedMenu(reason)
    release()
    pedMenu=nil
    focus(false)
    heldPed=nil
    brawl.refresh()
    if reason then appearanceApplied(reason) end
end

RegisterNetEvent('bm_appearance:pedHint',function(message)
    SendNUIMessage({type='creatorHint',message=message})
end)

RegisterNetEvent('bm_appearance:pedMenu',function(ticket,id,row,rules)
    local ped=PlayerPedId()
    local function reject(message)
        TriggerServerEvent('bm_appearance:pedCancel',id)
        SendNUIMessage({type='creatorHint',message=message})
        print('[bm_appearance] /pedmenu declined. '..message)
    end
    if inEntry or not activeTicket or ticket~=activeTicket or not currentLook then
        return reject('Select a character and finish spawning first.')
    end
    -- The completed model state (2) persists after a successful spawn.
    if pending or staging or restoring or GetPlayerModelChangeState()==1 then
        return reject('Wait for your appearance to finish loading, then try /pedmenu again.')
    end
    if ped==0 or not DoesEntityExist(ped) or IsEntityDead(ped) or IsPedInAnyVehicle(ped,false,false,false) then
        return reject('Stand on foot with a living character to use /pedmenu.')
    end
    if rules and rules.retail and rules.retail.ink then
        rules.retail.zones=BMStores.data.zones
        rules.retail.inkFinish=BMStores.data.inkFinish
        rules.retail.inkSlots={}
        for _,item in ipairs(wardrobe) do
            if item.group=='Tattoos' then
                local slot=slotOf(tonumber(item.id,16))
                if slot~=0 then rules.retail.inkSlots[item.id]=('%08X'):format(slot) end
            end
        end
    end
    warm.rosterView=nil
    pedMenu={id=id,ped=ped,shop=rules and rules.retail and not rules.retail.room,position=GetEntityCoords(ped,false),heading=GetEntityHeading(ped)}
    inEntry=true
    hold(ped)
    focus(true)
    viewForward,viewPed=nil,nil
    pedTurn,framing,zoom=0,'body',1.24
    CreateThread(entryLoop)
    SendNUIMessage({type='bmPedMenu',id=id,row=row,rules=rules})
end)

RegisterNUICallback('arrivalReady', function(_, reply)
    reply({ok=opened})
    if opened then TriggerEvent('bm_appearance:interfaceReady') end
end)

RegisterNUICallback('characterScene', function(data, reply)
    if not opened or not inEntry or type(data) ~= 'table' or staging then return reply({ok = false}) end
    local action = data.action
    if not BMConfig.debug and (action=='inspectLook' or action=='parts' or action=='repairTop') then
        return reply({ok=false,error='Debug mode is disabled.'})
    end
    if action=='body' then
        return reply({ok=bodyReady and shape(PlayerPedId(),data.body)})
    end
    if action=='repairTop' then
        local item=type(data.id)=='string' and byHash[tonumber(data.id,16)]
        local preset=BMConfig.find(BMConfig.presets,data.preset)
        local ped=PlayerPedId()
        if not direct or not item or not preset or GetEntityModel(ped)~=tonumber(preset.model)
            or not ({Tank=true,top=true,Shirts=true,Hoodies=true,outer=true,Sweatshirts=true,Vests=true})[item.slot] then
            return reply({ok=false,error='Select a worn upper garment on a compatible client.'})
        end
        staging=true
        CreateThread(function()
            local ok,result,why,applied=pcall(function()
                local parts=captureSlots()
                local hash=tonumber(item.id,16)
                local part=parts[slotOf(hash)]
                if not part or part.hash~=hash then return nil,'Wait for the selected garment to load.' end
                return restoreStyles(ped,tonumber(preset.model),readStyles(parts),parts,true)
            end)
            staging=false
            if not ok or not result or not applied then
                return reply({ok=false,error=(ok and why) or 'Cannot verify the complete outfit. Reset the preview.'})
            end
            reply({ok=true})
        end)
        return
    end
    if action=='wearing' then
        local preset=BMConfig.find(BMConfig.presets,data.preset)
        if not preset or GetEntityModel(PlayerPedId())~=tonumber(preset.model) then return reply({ok=false}) end
        return reply({ok=true,layers=wearingNow()})
    end
    if action=='inspectLook' then
        if type(JdmLookReport)~='function' then return reply({ok=false,error='Variation reader requires a client with look inspection.'}) end
        local index=math.tointeger(data.index or 0)
        local model=GetEntityModel(PlayerPedId())
        if not index or index<0 or index>512 or (index>0 and data.model~=('%016X'):format(model)) then
            return reply({ok=false,error='Reopen Part IDs for the current model.'})
        end
        local total,key,parts,refs,components=JdmLookReport(index)
        if not total and key=='pending' and index>0 then
            CreateThread(function()
                local deadline=GetGameTimer()+13000
                repeat
                    Wait(120)
                    if not opened or not inEntry or GetEntityModel(PlayerPedId())~=model then
                        return reply({ok=false,error='The character changed.'})
                    end
                    total,key,parts,refs,components=JdmLookReport(-1)
                until total or key~='pending' or GetGameTimer()>deadline
                if not total or type(parts)~='table' or #parts==0 then
                    return reply({ok=false,error=key=='pending' and 'Timed out. Please retry.' or key})
                end
                local report=('Model %016X\nVariation %d / %d   Look %08X\nSlot      Item      Variant   Label (provisional)\n\n%s'):format(
                    model,index,total,key,reportParts(parts))
                local assets={'Asset references (outfit)'}
                if not refs then
                    assets[2]='Requires a client with asset references.'
                elseif refs.count<0 then
                    assets[2]='Unavailable (read failed)'
                else
                    assets[2]=('%d / %d captured'):format(#refs,refs.count)
                    if #refs<refs.count then assets[2]=assets[2]..' (client limit)' end
                    for n,ref in ipairs(refs) do
                        assets[#assets+1]=('Ref %02d  %08X.%08X.%08X'):format(n,ref[1],ref[2],ref[3])
                    end
                end
                local meta={'MetaPed components'}
                if not components then
                    meta[2]='Requires a client with component scanning.'
                elseif components.count<0 or components.count~=#components then
                    meta[2]='Unavailable (read failed). Try Refresh.'
                else
                    local matched,extra={},0
                    meta[2]=''
                    meta[3]='No.  Slot      Item      Label (provisional)'
                    for i,row in ipairs(components) do
                        local note='  [component only]'
                        for k,it in ipairs(parts) do
                            if not matched[k] and it.hash==row.hash then
                                local slot=wornSlot(it)
                                if slot==0 then slot=(it.category or 0)&0xffffffff end
                                if slot==row.category then matched[k]=true note='' break end
                                note='  [same item, different slot]'
                            end
                        end
                        if note~='' then extra=extra+1 end
                        local label=anatomy[row.category] or labels[row.category] or (byHash[row.hash] or {}).group or 'Unknown'
                        meta[#meta+1]=('%03d  %08X  %08X  %s%s'):format(i,row.category,row.hash,label,note)
                    end
                    meta[2]=('%d components | %d unmatched | %d outfit rows unmatched'):format(
                        #components,extra,#parts-#components+extra)
                end
                reply({ok=true,report=report..'\n\n'..table.concat(assets,'\n')..'\n\n'..table.concat(meta,'\n')})
            end)
            return
        end
        return reply({ok=index==0 and total~=nil,total=total,model=('%016X'):format(model),error=not total and key or nil})
    end
    if action=='parts' then
        if type(GetPlayerOutfit)~='function' then return reply({ok=false}) end
        local current=reportParts()
        local function diagnostic(fn)
            if type(fn)=='function' then
                local ok,value=pcall(fn)
                if ok then return value end
            end
        end
        local parts=diagnostic(GetPlayerOutfitComponents)
        if type(parts)=='table' then
            local lines={'MetaPed components (slot / item)'}
            for _,part in ipairs(parts) do
                if type(part)=='table' and math.tointeger(part.category) and math.tointeger(part.hash) then
                    lines[#lines+1]=('%08X  %08X'):format(part.category,part.hash)
                end
            end
            current=current..'\n\n'..table.concat(lines,'\n')
        end
        if type(GetPlayerOutfitRefs)=='function' then
            local token=diagnostic(GetPlayerOutfitRefs)
            -- Opaque, local diagnostics only. Never save this as an outfit.
            current=current..'\n\nBase outfit snapshot: '..(type(token)=='string' and #token>0
                and ('captured (%d bytes)'):format(#token) or 'unavailable')
        end
        local model=GetEntityModel(PlayerPedId())
        if model==0x6C2387A40935EBEE or model==0x8C80750D8E0785FB then
            local ids={}
            for _,slot in ipairs({'1B3E549C','1D4C528A','777EC6EF','3F7F3587'}) do
                local pair,n=current:match('\n'..slot..'  (%x+)  (%x+)')
                ids[#ids+1]=slot..'='..(pair and (pair..'/'..n) or 'missing')
            end
            current=current..'\n\nPolice slots (shirt, trousers, boots, badge)\n'..table.concat(ids,' ')
        end
        return reply({ok=true,report=(changes and ('Other slot differences\n'..changes..'\n\n') or '')..('Model %016X\nSlot      Item      Variant   Label (provisional)\n\nBefore edits\n%s\n\nCurrent\n%s%s'):format(
            model,originalParts or 'No edits captured yet',current,lastAttempt and ('\n\nLast failed read\n'..lastAttempt) or '')})
    end
    if action=='pedCancel' and pedMenu then
        staging=true
        CreateThread(function()
            local ok,restored=pcall(function()
                local preset=BMConfig.find(BMConfig.presets,currentLook.bm_ped)
                if not preset then return false end
                local ped=applyPed(preset)
                if not ped then return false end
                local dressed=restoreAppearance(ped,preset)
                if bodyReady then shape(ped,currentLook.body or {}) end
                return dressed
            end)
            TriggerServerEvent('bm_appearance:pedCancel',pedMenu.id)
            staging=false
            finishPedMenu(ok and restored and 'cancel' or nil)
            if not ok or not restored then SendNUIMessage({type='creatorHint',message='Edits discarded. Reconnect to reload the saved appearance.'}) end
            reply({ok=true})
        end)
        return
    end
    if pedMenu and (action=='stage' or action=='close') then return reply({ok=false}) end
    if action == 'close' then
        warm.rosterView=nil
        clearCamera()
        return reply({ok = true})
    end
    if action=='camera' or action=='preview' then setLayout(data.layout) end
    if action == 'camera' then
        if warm.flying then return reply({ok=false}) end
        if camera and previewSite and previewSite.wall and (data.turn or data.reset) then
            warm.orbit=data.reset and 0 or math.max(-55,math.min(55,(warm.orbit or 0)+(data.turn=='left' and -18 or 18)))
            viewForward=nil
        end
        if not camera then return reply({ok = false}) end
        pedTurn = (pedTurn + (data.turn == 'left' and -30 or data.turn == 'right' and 30 or 0)) % 360
        if data.reset then
            pedTurn,zoom,framing=0,1.24,'body'
            if lostFrames>=5 then
                if DoesCamExist(camera) then DestroyCam(camera,false) end
                camera,viewForward=nil,nil
            end
        end
        if pedMenu and pedMenu.shop and (data.reset or type(data.orbit)=='number') then
            pedMenu.orbit=data.reset and 0 or math.max(-180,math.min(180,data.orbit))
            -- Rebuild the lens from the initial heading. posePreview faces the shifted lens.
            viewForward=nil
            pedTurn=0
        end
        if frames[data.frame] then framing = data.frame end
        if tonumber(data.zoom) then zoom = math.max(0.7,math.min(1.6,data.zoom)) end
        if tonumber(data.angle) then pedTurn = data.angle % 360 end
        if data.turn or data.angle or data.reset then posePreview(PlayerPedId(),false) end
        if data.frame then
            BMStores.trace(('[bm_appearance] Camera request %s, target %.3f %.3f'):format(framing,centreX,centreY))
        end
        return reply({ok=framePreview(),frame=framing})
    end
    local preset = BMConfig.find(BMConfig.presets, data.preset)
    local destination = action == 'preview' and ((data.roster and not pedMenu and BMConfig.selector) or BMConfig.room or BMConfig.studio) or (BMConfig.spawnSelector and BMConfig.find(BMConfig.spawns,data.destination) or (not BMConfig.spawnSelector and data.spawnPoint))
    if action=='stage' and BMConfig.spawnSelector and data.destination=='__last' then
        destination=preparedLast and preparedLast.ticket==data.ticket and preparedLast.point
    end
    if not preset or not destination or (action ~= 'preview' and action ~= 'stage') then return reply({ok = false}) end
    if action == 'stage' and type(data.ticket) ~= 'number' then return reply({ok = false}) end
    warm.rosterView=action=='preview' and data.roster==true and not pedMenu
    staging = true
    placement = nil
    CreateThread(function()
        local sceneStarted=GetGameTimer()
        local warning,bodyControls,hairProfile,styleProfile,unsupported
        local ran, success, problem, unchanged, conflict = pcall(function()
            local others
            -- A healthy lineup has a fixed owner and one local ped per remaining slot.
            local switching=warm.rosterView and warm.owner and data.wallKey and camera
                and DoesCamExist(camera) and warm.signature==warm.layoutKey(data)
            if switching then
                local owner=warm.owner.key==data.wallKey
                local item=owner and warm.owner or warm.extras[data.wallKey]
                if owner or warm.showExtra(item) then
                    warm.previous=appliedLens
                    previewSite=item.site
                    warm.orbit,viewForward,framing=0,nil,'body'
                    if not framePreview(false,previewSite) then return false,'Camera unavailable' end
                    return true
                end
                -- Only promote a slot to the player if its local spawn failed.
                print('[bm_appearance] Wall ped unavailable, using player preview')
            end
            if action=='preview' and not pedMenu then
                warm.stopLean()
                warm.orbit=0
                if warm.rosterView and BMConfig.selector then
                    if switching then warm.previous=appliedLens else clearCamera() end
                    destination,others=warm.arrange(data)
                    if switching then warm.populate(others) end
                    data.reposition=true
                elseif previewSite~=destination then
                    clearCamera()
                    data.reposition=true
                end
            end
            -- Aim at the room itself before waiting for model or clothing streaming.
            if action=='preview' and data.roster and not pedMenu and destination.fixed then
                warm.loadingRoster=true
                pcall(warm.mask,PlayerPedId())
                local at=vector3(destination.x,destination.y,destination.z)
                SetFocusPosAndVel(at,vector3(0.0,0.0,0.0))
                if destination.interior then pcall(warm.room) end
                previewSite=destination
                pedTurn,zoom,framing,viewForward=0,1.24,'body',nil
                if not warm.previous and framePreview(false,destination) then
                    Wait(0)
                    SendNUIMessage({type='bmRoomLive'})
                end
            end
            local sameModel=GetEntityModel(PlayerPedId())==tonumber(preset.model)
            if action=='preview' and (data.reposition or not sameModel) and not pedMenu then
                local ok,why=pcall(brawl.prepare,preset)
                if not ok then print('[bm_appearance] Brawl lookup failed',why) end
                sameModel=GetEntityModel(PlayerPedId())==tonumber(preset.model)
            end
            -- Explicit private creator recovery only. VI:MP ignores same-model
            -- changes, so leave the damaged instance before requesting it again.
            if data.reloadModel and action=='preview' and not data.roster and not pedMenu and sameModel then
                local prefix=preset.group=='Men' and 'man-' or 'woman-'
                local alternate=BMConfig.find(BMConfig.presets,prefix..'casual')
                if not alternate or tonumber(alternate.model)==tonumber(preset.model) then
                    alternate=BMConfig.find(BMConfig.presets,prefix..'sport')
                end
                if not alternate or tonumber(alternate.model)==tonumber(preset.model) or not applyPed(alternate) then
                    return false,'Could not refresh the preview. Reopen character selection.'
                end
                sameModel=false
            end
            -- A resource reload can inherit a damaged live model. VI:MP ignores
            -- same-model requests. Recreate it once before replaying saved NPC pieces.
            if inEntry and not pedMenu and (warm.rosterView or action=='stage') and not warm.checkedInherited then
                warm.checkedInherited=true
                if sameModel and reader.hasNpc(data.wear) and not reader.useSnapshots() then
                    local alternate=BMConfig.find(BMConfig.presets,preset.group=='Men' and 'man-casual' or 'woman-casual')
                    if alternate and tonumber(alternate.model)~=tonumber(preset.model) then
                        local switched=applyPed(alternate)
                        if switched then sameModel=false end
                    end
                end
            end
            local ped, err = applyPed(preset)
            if not ped then return false, err end
            -- Stream the room during the model's outfit snapshot wait.
            -- In-place edits and actual spawn placement keep their own paths.
            if action=='preview' and not pedMenu then
                if not camera or data.reposition or not previewSite then
                    -- Always place at the requested scene, including after an editor round trip.
                    local placed,spot=place(ped,destination)
                    if not placed and destination.fixed then
                        return false,'Studio collision or interior not ready. Retry the preview.'
                    end
                    if not placed and destination.interior and BMConfig.alternateRoom and destination~=BMConfig.alternateRoom then
                        destination=BMConfig.alternateRoom
                        placed,spot=place(ped,destination)
                    end
                    if not placed and destination.interior then
                        destination=BMConfig.studio
                        placed,spot=place(ped,destination)
                        print('[bm_appearance] Preview rooms unavailable, using outdoor studio')
                    end
                    if not placed then return false,'The preview location could not load.' end
                    destination=spot or destination
                    previewSite=destination
                    if others and not switching then warm.populate(others) end
                end
            end
            if BMConfig.clothingAfterEntry=='inventory' then
                data.wear=BMConfig.cosmeticChoices(data.wear)
            end
            local dressed,why,blocked,layers,hair,styles
            if BMOutfit and BMOutfit.enabled() then
                local loading=action=='stage' or warm.rosterView
                local started=GetGameTimer()
                local ranLook
                ranLook,dressed,why,blocked,layers,hair,styles=pcall(reader.sceneLook,ped,preset,data,loading,sameModel)
                BMStores.trace(('[BM3] %s mode=%s elapsed=%dms ok=%s'):format(action,tostring(BMConfig.fastLoad),GetGameTimer()-started,tostring(ranLook and dressed==true)))
                if not ranLook or not dressed then
                    print('[BM3] Clothing deferred: '..tostring(ranLook and why or dressed))
                    if loading and PlayerPedId()==ped and GetEntityModel(ped)==tonumber(preset.model) then
                        dressed,why=true,nil
                    elseif not ranLook then
                        dressed,why,blocked=false,'Could not preview this change. Try another piece.',true
                    end
                elseif loading then
                    if why then print('[BM3] '..tostring(why)) end
                    why=nil
                end
            elseif action=='stage' or warm.rosterView then
                if reader.hasNpc(data.wear) then
                    -- An optional outfit read must never strand a valid, placed character.
                    local ranRestore
                    ranRestore,dressed,why=pcall(reader.restoreSavedLook,ped,preset,data.wear,data.hair or nil,data.styles or nil)
                    if not ranRestore then
                        print('[BM3] Outfit read failed during '..action..': '..tostring(dressed))
                        if PlayerPedId()~=ped or GetEntityModel(ped)~=tonumber(preset.model) then
                            return false,'Character changed. Select the character again.'
                        end
                        dressed,why=true,'Could not load saved clothing. Your outfit is unchanged.'
                    end
                else
                    dressed,why=dress(ped,preset,data.wear,data.hair or nil,data.styles or nil,true)
                end
            else
                dressed,why,blocked,layers,hair,styles=dress(ped,preset,data.wear,
                    data.hair or nil,data.styles or nil,data.reposition or data.restoreStyles)
            end
            hairProfile,styleProfile=hair,styles
            if not dressed then return false,why,blocked and sameModel,layers end
            warning=why
            if action=='preview' then unsupported=checkCosmetics() end
            if bodyReady then
                local accepted
                accepted,bodyControls=shape(ped,data.body or {})
                if not accepted then warning='Body preview unavailable on this model.' end
            end
            if action=='stage' then
                if camera and previewSite and previewSite.wall and BMConfig.departWall and BMConfig.arrival.enabled then
                    warm.flying=true
                    local lens=appliedLens
                    local ok,travel=pcall(BMConfig.departWall,camera,previewSite,destination,lens,function() return opened and inEntry and camera~=nil end,warm.stopLean)
                    if not ok or not travel then warm.flying=nil end
                end
                warm.stopLean()
                warm.clearWall()
                if not place(ped,destination) then
                    return false,'The location is taking too long to load. Try another spawn.'
                end
            elseif not pedMenu then
                if data.reposition or not sameModel or not camera then
                    -- A frozen player can still report the previous heading on the
                    -- placement tick. Commit the studio pose before reading it.
                    SetEntityHeading(ped,previewSite.heading)
                    Wait(0)
                    Wait(0)
                end
            end
            if data.reposition then pedTurn, zoom,viewForward = 0, 1.24,nil end
            if frames[data.frame] then framing = data.frame end
            if action == 'preview' then
                posePreview(ped,true)
                for attempt=1,12 do
                    if not opened or PlayerPedId()~=ped then break end
                    if framePreview() then
                        if warm.previous then return true end
                        if not pedMenu and data.reposition then
                            for i=1,12 do
                                if not calibration or not opened or not camera then break end
                                Wait(0)
                                if opened and camera then framePreview(true) end
                            end
                        end
                        return true
                    end
                    Wait(250)
                end
                return false, 'The preview camera could not start. Try again.'
            end
            if not warm.flying then clearCamera() end
            placement = {ticket = data.ticket, destination = destination, travelWarning=reader.hasNpc(data.wear) and warning}
            return true
        end)
        if warm.loadingRoster then
            warm.reveal()
            ClearFocus()
        end
        if BMConfig.debug and (action=='stage' or action=='preview') then
            print(('[BM3 measure] %s mode=%s ms=%d rejected=%d'):format(action,tostring(BMConfig.fastLoad),
                GetGameTimer()-sceneStarted,(ran and success) and 0 or 1))
        end
        if ran and success and action=='preview' then
            local preview=PlayerPedId()
            local ok,err=pcall(warm.recoverPreview,preview,tonumber(preset.model),function()
                return opened and staging and camera~=nil
            end)
            if not ok then print('[bm_appearance] Preview opacity check failed',err) end
            local checked,issue=pcall(warm.visibilityWarning,preview)
            if checked and issue then warning=issue..(warning and (' '..warning) or '') end
        end
        if ran and success and warm.rosterView and not warm.lean then pcall(warm.startLean,PlayerPedId()) end
        if warm.previous then
            if ran and success and camera and opened and inEntry then
                local moved=pcall(warm.pan)
                if not moved then pcall(framePreview,false,previewSite) end
            end
            warm.previous=nil
        end
        if warm.flying and not (ran and success) then clearCamera() end
        staging = false
        if not ran then
            print(('[bm_appearance] Character scene failed: %s'):format(success))
            reply({ok = false, error = 'VI:MP could not prepare the character scene.'})
        else
            reply({ok = success == true, stopRetry=not success and lastAttempt~=nil and not unchanged, warning=warning, unsupported=unsupported, hair=hairProfile, styles=styleProfile, layerConflict=conflict, appliedWear=success and action=='preview' and data.wear or nil, bodyControls=bodyControls, unchanged=unchanged, error = not success and problem or nil})
        end
    end)
end)

RegisterNUICallback('characterRequest', function(data, reply)
    if not opened or type(data) ~= 'table' or pending then
        return reply({ok = false, error = 'A character request is already in progress.'})
    end
    if pedMenu and ((data.action~='bmBuy' and data.action~='bmSet' and data.action~='pedSave' and data.action~='saveBody' and data.action~='saveOutfit' and data.action~='cancelOutfit')
        or data.menu~=pedMenu.id) then return reply({ok=false,error='Finish or cancel this edit.'}) end
    if data.action == 'enter' and (not placement or placement.ticket ~= data.ticket) then
        return reply({ok = false, error = 'Load your spawn before entering.'})
    end
    sequence = sequence + 1
    local request = sequence
    pending = {id = request, reply = reply, ticket = data.ticket, action=data.action}
    local function send()
        if pending and pending.id==request then TriggerServerEvent('bm_appearance:characterRequest',request,data) end
    end
    local action=data.action
    data.outfit=nil
    if BMOutfit and BMOutfit.enabled() and
        (action=='saveOutfit' or action=='appearance' or action=='create' or action=='pedSave') then
        local preset=BMConfig.find(BMConfig.presets,data.preset)
        local ped=PlayerPedId()
        CreateThread(function()
            local ok,o=pcall(BMOutfit.forSave,ped,preset and preset.model,data)
            if not pending or pending.id~=request then return end
            if (not ok or not o) and BMConfig.fastLoad==true then
                pending=nil
                return reply({ok=false,error='Outfit, body or skin tone incomplete. Wait for the model to load or reset the preview, then save again.'})
            end
            if ok then data.outfit=o end
            send()
        end)
    else
        if action=='enter' and BMOutfit and BMOutfit.staged and BMOutfit.staged.ticket==data.ticket then
            data.outfit=BMOutfit.staged.outfit
        end
        send()
    end
    SetTimeout(10000, function()
        if not pending or pending.id ~= request then return end
        local expired = pending
        pending = nil
        expired.reply({ok = false, retry = true, error = 'The server did not answer. Try again.'})
    end)
end)

-- Run independently of entry. A ticket, character or wardrobe change
-- invalidates the check, including while native outfit jobs are pending.
function reader.checkSpawn()
    if not reader.useSnapshots() then return end
    local look,ticket,epoch,ped=currentLook,activeTicket,generation,PlayerPedId()
    local preset=look and BMConfig.find(BMConfig.presets,look.bm_ped)
    if not preset or not ticket then return end
    local baseline=BMOutfit.entryComponents
    BMOutfit.entryComponents=nil
    local components=baseline and baseline.ticket==ticket and baseline.seen or nil
    local function valid()
        return activeTicket==ticket and currentLook==look and generation==epoch
            and BMStores.canBrowse() and not pending and PlayerPedId()==ped
            and DoesEntityExist(ped) and not (IsEntityDead and IsEntityDead(ped))
    end
    CreateThread(function()
        local ready=0
        for i=1,60 do
            Wait(250)
            if not valid() then return end
            if (not BMConfig.arrivalActive or not BMConfig.arrivalActive())
                and not GetIsLoadingScreenActive() and IsScreenFadedIn()
                and HasCollisionLoadedAroundEntity(ped) then
                ready=ready+1
                if ready>=3 then
                    local ran,ok,result=pcall(BMOutfit.checkSpawn,ped,preset,look,valid,components)
                    if not valid() then return end
                    if ran and ok and (result=='snapshot' or result=='rebuild') and bodyReady and look.body then shape(ped,look.body) end
                    if not ran or ok==false then print('[BM3] Post-spawn outfit verification failed')
                    else BMStores.trace('[BM3] Post-spawn outfit: '..tostring(result)) end
                    return
                end
            else ready=0 end
        end
    end)
end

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
            BMStores.trace(('[bm_appearance] Entry ped=%s collision=%s loading=%s fadedIn=%s'):format(
                tostring(valid), tostring(collision), tostring(loading), tostring(faded)))
        end
        if valid and not loading and faded then return end
        if tick >= 4 and tick < 40 and collision and loading and not attempted then
            attempted = true
            BMStores.trace('[bm_appearance] Closing game loading screen after confirmed spawn')
            ShutdownLoadingScreen()
        end
    end
end

RegisterCommand('switchcharacter',function()
    if activeTicket and not inEntry then TriggerServerEvent('bm_appearance:requestLogout') end
end,false)
RegisterNetEvent('bm_appearance:characterResponse', function(request, response)
    if request==-1 and type(response)=='table' then return warm.receive(response) end
    if not pending or pending.id ~= request or type(response) ~= 'table' then return end
    if pending.action=='prepare' then
        preparedLast=response.ok and response.destination=='__last' and {ticket=response.ticket,point=response.spawnPoint} or nil
    end
    local reply, ticket = pending.reply, pending.ticket
    pending = nil
    if response.ok and response.updated and pedMenu then
        currentLook=response.updated
        finishPedMenu('edit')
    end
    if response.ok and response.entered then
        activeTicket=ticket
        selectedCitizen=response.entered.citizen_id
        local destination = placement and placement.destination
        local travelWarning=placement and placement.travelWarning
        currentLook = response.entered.appearance
        placement = nil
        release()
        focus(false)
        if destination then CreateThread(finishWorldEntry) end
        if destination then TriggerEvent('playerSpawned', destination) end
        brawl.refresh()
        appearanceApplied('entry')
        if destination and BMConfig.beginArrival then BMConfig.beginArrival() end
        reader.checkSpawn()
        if travelWarning then SendNUIMessage({type='creatorHint',message=travelWarning..' Use /bmrefit to retry.'}) end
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

RegisterNetEvent('bm_appearance:checkLogout',function(ticket)
    if inEntry or not activeTicket or activeTicket~=ticket then return end
    local ped=PlayerPedId()
    local reason
    if pending or staging or restoring or GetPlayerModelChangeState()==1 then
        reason='Wait for the character to finish loading.'
    elseif ped==0 or not DoesEntityExist(ped) or IsEntityDead(ped) then
        reason='Respawn before switching characters.'
    elseif IsPedInAnyVehicle(ped,false,false,false) then
        reason='Step out of the vehicle before switching characters.'
    end
    if reason then return SendNUIMessage({type='creatorHint',message=reason}) end
    TriggerServerEvent('bm_appearance:confirmLogout',ticket)
end)

RegisterNetEvent('bm_appearance:backToSlots',function(ticket)
    if inEntry or not activeTicket or activeTicket~=ticket then return end
    inEntry=true
    clearCopies()
    if bodyReady then shape(PlayerPedId(),{}) end
    selectedCitizen=nil
    activeTicket,currentLook,heldPed,placement=nil,nil,nil,nil
    if BMOutfit then BMOutfit.clear() end
    pedTurn,framing,zoom=0,'body',1.24
    if BMConfig.endArrival then BMConfig.endArrival() end
    TriggerEvent('bm_appearance:leavingCharacter')
    hold(PlayerPedId())
    CreateThread(entryLoop)
    SendNUIMessage({type='bmReturnToSlots'})
end)

local function restore()
    if inEntry or not currentLook or not activeTicket then return end
    generation = generation + 1
    if restoring then return end
    restoring = true
    CreateThread(function()
        local started
        repeat
            started = generation
            Wait(600)
            if inEntry or not currentLook then break end
            local preset = BMConfig.find(BMConfig.presets,currentLook.bm_ped)
            local ok, result, reason = pcall(function()
                if not preset then return false, 'Unknown character model.' end
                local ped, err = applyPed(preset)
                if not ped then return false, err end
                local dressed,why=restoreAppearance(ped,preset)
                if inEntry or generation~=started or not currentLook then return false, "Appearance changed." end
                if dressed and bodyReady then shape(ped,currentLook.body or {}) end
                brawl.refresh()
                return dressed,why
            end)
            if ok and result and generation==started then
                appearanceApplied('restore')
                reader.checkSpawn()
            elseif generation==started then
                print('[bm_appearance] Appearance reload failed: '..tostring(reason or result))
            end
        until generation == started
        restoring = false
    end)
end

AddEventHandler('vimp-death:respawned',restore)
RegisterNetEvent('bm_appearance:restoreLook',function(id,wear)
    if inEntry or not activeTicket or not currentLook then return end
    if BMConfig.clothingAfterEntry=='inventory' then wear=BMConfig.cosmeticChoices(wear) end
    currentLook = {bm_ped=id,wear=wear,body=currentLook and currentLook.body,
        hair=currentLook and currentLook.bm_ped==id and currentLook.hair or nil,
        styles=currentLook and currentLook.bm_ped==id and currentLook.styles or nil}
    restore()
end)

if BMConfig.debug then
RegisterCommand('bmroom',function()
    if inEntry then return end
    local ped=PlayerPedId()
    local p=GetEntityCoords(ped,false)
    local line=('room = {interior=true, x=%.3f, y=%.3f, z=%.3f, heading=%.2f},'):format(p.x,p.y,p.z,GetEntityHeading(ped))
    print('[BM ROOM] '..line)
    SendNUIMessage({type='creatorHint',message=line})
end,false)
if type(RegisterKeyMapping)=='function' then
    RegisterKeyMapping('bmroom','Log Creator room position and heading','keyboard','HOME')
end

end

BMConfig.installInventory({
    read=captureSlots, anatomy=anatomy, slot=slotOf, matches=matches, catalogue=byHash,
    session=function()
        if not activeTicket or not selectedCitizen or inEntry or staging or pedMenu or
            (restoring and not BMConfig.inAppearanceCallback) or not currentLook then return end
        local preset=BMConfig.find(BMConfig.presets,currentLook.bm_ped)
        if not preset then return end
        return selectedCitizen,activeTicket,generation,preset.group=='Men' and 1 or 2
    end
})

function BMStores.canBrowse() return activeTicket and not inEntry and not staging and not pedMenu and not restoring and not BMStores.bagBusy end
if BMStores.startTravel then
-- Manual retry on the current model only. No character switch, save or inventory transfer.
RegisterCommand('bmrefit',function()
    if not BMStores.canBrowse() or pedMenu or pending or not currentLook or not reader.hasNpc(currentLook.wear) then return end
    local look,ped,ticket=currentLook,PlayerPedId(),activeTicket
    local preset=BMConfig.find(BMConfig.presets,look.bm_ped)
    if not preset or GetEntityModel(ped)~=tonumber(preset.model) or IsEntityDead(ped) then return end
    restoring=true
    CreateThread(function()
        local started=generation
        local function valid()
            return generation==started and look==currentLook and ticket==activeTicket and not inEntry and not pedMenu
        end
        local ran,ok,msg=pcall(reader.restoreSavedLook,ped,preset,look.wear,look.hair,look.styles,valid)
        restoring=false
        if generation~=started then restore()
        elseif valid() then
            SendNUIMessage({type='creatorHint',message=ran and ok and (msg or 'Saved clothing checked.') or 'Could not check clothing.'})
        end
    end)
end,false)

BMStores.startTravel({
    session=function() if activeTicket and currentLook and not inEntry and not staging and not restoring then return selectedCitizen end end,
    slot=slotOf,live=reader.live,body=anatomy,screen=screenPoint,matches=matches,catalogue=byHash,
    update=function(look)
        currentLook=look
        reader.sample,reader.untilTime=nil,nil
        owner,ownerModel=nil,nil
        originals,hiddenLayers,bodyBaseline,omitted={},{},{},{}
        outstanding,changes,originalParts=nil,nil,nil
    end
})
end
