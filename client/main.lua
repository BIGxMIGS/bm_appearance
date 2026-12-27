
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
    local actor=warm.lean
    warm.lean=nil
    if actor and actor==PlayerPedId() and DoesEntityExist(actor) then pcall(ClearPedTasksImmediately,actor,false,false) end
end
function warm.leanAt(actor,seat)
    if not seat or not seat.wall or not seat.scenario or not TaskStartScenarioInPlaceHash then return end
    SetEntityHeading(actor,seat.heading)
    local ran,accepted=pcall(TaskStartScenarioInPlaceHash,actor,seat.scenario,-1,true,false,0,false)
    return ran and accepted~=false
end
function warm.startLean(actor)
    if actor~=PlayerPedId() or not previewSite or not previewSite.wall then return end
    freePose()
    ClearPedTasksImmediately(actor,false,false)
    if warm.leanAt(actor,previewSite) then warm.lean=actor end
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
-- One fixed, camera-side fill. Do not tie its lifetime to wardrobe jobs,
-- camera interpolation, animation bones or the slower scene refresh.
function warm.studioLight()
    if not anchor or not viewForward or warm.rosterView or warm.flying
        or (previewSite and previewSite.wall) or not camera or not opened then return end
    local power=math.min(3,tonumber(BMConfig.studioFill) or 1)
    if power<=0 or type(DrawLightWithRange)~='function' then return end
    local x,y=viewForward.x,viewForward.y
    local pos=vector3(anchor.x+1.45*x-.25*y,anchor.y+1.45*y+.25*x,anchor.z+.63)
    DrawLightWithRange(pos,255,245,235,4.5,1.65*power)
end
local function entryLoop()
    while inEntry do
        local ped = PlayerPedId()
        if opened and ped ~= 0 and DoesEntityExist(ped) then hold(ped) end
        if warm.loadingRoster then pcall(warm.mask,ped) end
        if opened and camera and not warm.flying then
            pcall(warm.studioLight)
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

        if collision and ready then
            if not destination.scout then return true end
            local ok,spot,reason=pcall(findStudioSpot,ped,destination,pinnedRoom)
            if ok and spot then
                SetEntityCoordsNoOffset(ped,vector3(spot.x,spot.y,spot.z),false,false,false,-1.0)
                SetEntityHeading(ped,spot.heading)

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

local wardrobe, byHash = {}, {}
local changedAt

local hairSlot=0x864B03AE
local hatSlot=0x9925C067
local slots = {}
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
    if math.tointeger(part.category or 0) and (part.category or 0)~=0 then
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
local reader={}
function reader.outfit()
    return (GetPlayerOutfitNow and GetPlayerOutfitNow()) or GetPlayerOutfit() or {}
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

local direct=type(SetPlayerOutfitPiece)=='function'
if type(GetPlayerOutfit)=='function' and direct then
    for id,item in pairs(BMConfig.npcPieces or {}) do byHash[tonumber(id,16)]=item end
    wardrobe = BMConfig.loadWardrobe()
    for _,item in ipairs(wardrobe) do byHash[tonumber(item.id,16)] = item end
end

local wardrobeError
if type(GetPlayerOutfit)~='function' then
    wardrobeError='This client cannot read outfits (GetPlayerOutfit unavailable).'
elseif not direct then
    wardrobeError='No clothing editor available. Use VI:MP 0.3.9 or later.'
elseif #wardrobe==0 then
    wardrobeError='Wardrobe catalogue empty. Check bm_appearance/shared/wardrobe.json.'
end
if wardrobeError then print('[bm_appearance] '..wardrobeError) end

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
    local ok,rows,reason
    if type(GetPlayerOutfitNow)=='function' then ok,rows,reason=pcall(GetPlayerOutfitNow)
    end
    if not ok or type(rows)~='table' or #rows==0 or #rows>64 then return nil,nil,reason end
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
function reader.ready(ped,model)
    if not changedAt then return end
    local deadline=changedAt+2400
    changedAt=nil
    repeat
        if PlayerPedId()~=ped or GetEntityModel(ped)~=model then return end
        local rows=reader.live(ped,model)
        if rows then return end
        Wait(120)
    until GetGameTimer()>=deadline
end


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
                removable=direct and kind~=nil }
        end
    end
    for _,row in ipairs(list) do
        if counts[tonumber(row.slot,16)]~=1 then row.removable=false end
    end
    return list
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

local hairSlots={{'Hair',hairSlot},{'Hair colour',0x83BC550A}}
local function hairSnapshot(parts)
    local result={}
    for _,pair in ipairs(hairSlots) do
        local part=parts[pair[2]]
        if part then result[pair[1]]=('%08X%08X'):format(part.hash,part.variant or 0) end
    end
    return next(result) and result or nil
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

            end
        end
    end
    if brawl.styles[group] then return end
    local ok,hash=pcall(brawl.read,ped)
    if not ok or not hash or hash==0 or hash==0xffffffff or hash==0x802C604D then return end
    brawl.styles[group]=hash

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

        deadline = GetGameTimer() + 12000
        while GetPlayerModelChangeState() == 1 and GetGameTimer() < deadline do Wait(50) end
        ped = PlayerPedId()
        if GetPlayerModelChangeState() ~= 2 or ped == 0 or GetEntityModel(ped) ~= model then
            return nil, 'The game could not apply this preset. Try another appearance.'
        end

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
        if now - stableAt >= 2700 then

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
-- Stand-ins are private CreatePed entities and never enter character ownership or saves.
-- The owner is the player entity. Roster keys persist across camera changes.
warm.extras={}
function warm.removeExtra(key)
    local record=warm.extras[key]
    warm.extras[key]=nil
    local p=record and record.ped
    if p and p~=PlayerPedId() and DoesEntityExist(p) and GetEntityModel(p)==tonumber(record.model) then
        pcall(DeletePed,p)
    end
end
function warm.clearWall()
    warm.restoreControl(true)
    warm.owner,warm.signature,warm.middle,warm.previous=nil,nil,nil,nil
    for id in pairs(warm.extras) do warm.removeExtra(id) end
end
function warm.wallSite(n)
    local wall=BMConfig.selector
    local offset=(n-1)*(wall.spacing or 1.15)
    return {x=wall.x-math.cos(wall.heading)*offset,y=wall.y-math.sin(wall.heading)*offset,
        z=wall.z,heading=wall.heading,scenario=wall.scenario,wall=true,exact=true,fixed=true}
end
function warm.layoutKey(request)
    local signature={}
    for _,candidate in ipairs(request.lineup or {}) do
        signature[#signature+1]=candidate.key
    end
    return table.concat(signature,'|')
end
function warm.arrange(request)
    local wanted={}
    local n=0
    local seat
    for _,record in ipairs(request.lineup or {}) do
        if n>=math.min(32,BMConfig.maxCharacters or 5) then break end
        local preset=BMConfig.find(BMConfig.presets,record.preset)
        if preset and type(record.key)=='string' then
            n=n+1
            if record.key==request.wallKey then seat=n
            else wanted[record.key]={index=n,model=preset.model,site=warm.wallSite(n),body=record.body,look=record,preset=preset} end
        end
    end
    for id,entry in pairs(warm.extras) do
        local nextSeat=wanted[id]
        if not nextSeat or nextSeat.index~=entry.index or nextSeat.model~=entry.model
            or (entry.ped and not DoesEntityExist(entry.ped)) then warm.removeExtra(id) end
    end
    warm.signature=warm.layoutKey(request)
    warm.owner={key=request.wallKey,site=warm.wallSite(seat or 1)}
    warm.middle=n>1 and {radius=(n-1)*.5*(BMConfig.selector.spacing or 1.15)} or nil
    return warm.owner.site,wanted
end
function warm.showExtra(entry)
    local entity=entry and entry.ped
    if not entity or entity==PlayerPedId() or not DoesEntityExist(entity)
        or GetEntityModel(entity)~=tonumber(entry.model) then return false end
    if SetEntityVisible then SetEntityVisible(entity,true) end
    if SetEntityAlpha then SetEntityAlpha(entity,255,false) end
    return not warm.visibilityWarning(entity)
end
function warm.populate(wanted)
    if not CreatePed or not DeletePed then return end
    local waiting=0
    local function launch(id,record)
        local pos=record.site
        for attempt=1,2 do
            if warm.extras[id]~=record or not opened or not inEntry then return end
            local ok,p=pcall(CreatePed,4,record.model,pos.x,pos.y,pos.z,pos.heading,false,false)
            if ok and p and p~=0 and p~=PlayerPedId() then
                record.ped=p
                if warm.extras[id]~=record then pcall(DeletePed,p) return end
                FreezeEntityPosition(p,true)
                if SetEntityInvincible then SetEntityInvincible(p,true) end
                if SetBlockingOfNonTemporaryEvents then SetBlockingOfNonTemporaryEvents(p,true) end
                if SetPedCanRagdoll then SetPedCanRagdoll(p,false) end
                SetEntityCoordsNoOffset(p,vector3(pos.x,pos.y,pos.z),false,false,false,-1.0)
                SetEntityHeading(p,pos.heading)
                shape(p,record.body or {})
                warm.leanAt(p,pos)
                warm.showExtra(record)
                return true
            end
            Wait(160)
        end
    end
    for id,record in pairs(wanted) do
        if not warm.extras[id] then
            waiting=waiting+1
            warm.extras[id]=record
            CreateThread(function()
                local ran,placed=pcall(launch,id,record)
                if warm.extras[id]==record and not (ran and placed) then warm.removeExtra(id) end
                waiting=waiting-1
            end)
        end
    end
    local timeout=GetGameTimer()+5000
    while waiting>0 and opened and inEntry and GetGameTimer()<timeout do Wait(25) end
end
-- VI:MP only exposes outfit streaming for the controlled ped. Borrow one local
-- actor at a time while the private selector is covered. Never change models here.
function warm.take(p)
    if not DoesEntityExist(p) then return false end
    Citizen.InvokeNative(0x0AB768C90340657C,GetPlayerIndex(),p,true,false,false)
    for i=1,30 do
        Wait(50)
        if PlayerPedId()==p then return true end
    end
    return false
end
function warm.restoreControl(stop)
    local loan=warm.loan
    if not loan then return true end
    loan.cancelled=true
    for attempt=1,2 do
        if PlayerPedId()==loan.owner then break end
        if PlayerPedId()~=loan.actor or not DoesEntityExist(loan.owner)
            or GetEntityModel(loan.owner)~=loan.model then return false end
        if stop then
            pcall(Citizen.InvokeNative,0x0AB768C90340657C,GetPlayerIndex(),loan.owner,true,false,false)
            break
        end
        pcall(warm.take,loan.owner)
    end
    if PlayerPedId()~=loan.owner then return false end
    warm.loan=nil
    return true
end
function warm.dressWall(owner)
    if not BMConfig.wallOutfits then return true end
    local epoch,replace=generation,{}
    local deadline=GetGameTimer()+4000
    local function active()
        return generation==epoch and opened and inEntry and staging and warm.rosterView and warm.loadingRoster and not pedMenu
    end
    for _,entry in pairs(warm.extras) do entry.failed=not entry.dressed end
    for id,r in pairs(warm.extras) do
        if not active() or PlayerPedId()~=owner then return false end
        local actor=r.ped
        if not r.dressed then
            local status='skipped'
            if actor and actor~=owner and DoesEntityExist(actor) and GetEntityModel(actor)==tonumber(r.model)
                and Citizen and Citizen.InvokeNative and GetPlayerIndex and GetGameTimer()<deadline
                and BMOutfit.validate(r.look.outfit,r.model,r.look.wear,r.look.styles) then
                local loan={owner=owner,model=GetEntityModel(owner),actor=actor}
                warm.loan=loan
                local function valid()
                    return warm.loan==loan and not loan.cancelled and active() and warm.extras[id]==r
                        and r.ped==actor and PlayerPedId()==actor and GetGameTimer()<deadline
                end
                local ok,result=pcall(function()
                    ClearPedTasksImmediately(actor,false,false)
                    if not warm.take(actor) or not valid() then return 'transfer' end
                    local actual=BMOutfit.replay(actor,r.preset,r.look,valid)
                    if not actual or not valid() then return 'replay' end
                    shape(actor,r.body or {})
                    Wait(150)
                    if valid() and BMOutfit.checkSpawn(actor,r.preset,r.look,valid) and valid() then return 'matched' end
                    return 'verify'
                end)
                local back=warm.restoreControl()
                BMOutfit.issue=nil
                status=ok and result or 'exception'
                if not back then status='return' end
                if not back or not active() or warm.extras[id]~=r then
                    TriggerServerEvent('bm_appearance:wallSample',r.index,status)
                    return false
                end
                hold(owner)
                if status~='matched' and status~='transfer' then
                    -- A cancelled job can leave a half-dressed actor. Replace it with
                    -- a clean stand-in and promote this seat on the next click.
                    replace[id]=r
                elseif DoesEntityExist(actor) and GetEntityModel(actor)==tonumber(r.model) then
                    local pos=r.site
                    FreezeEntityPosition(actor,true)
                    SetEntityCoordsNoOffset(actor,vector3(pos.x,pos.y,pos.z),false,false,false,-1.0)
                    warm.leanAt(actor,pos)
                    r.dressed=status=='matched' and warm.showExtra(r)
                    r.failed=not r.dressed
                end
            end
            TriggerServerEvent('bm_appearance:wallSample',r.index,status)
        end
    end
    if next(replace) and active() then
        for id,r in pairs(replace) do
            warm.removeExtra(id)
            r.ped=nil
        end
        warm.populate(replace)
    end
    return active() and PlayerPedId()==owner
end

-- Only check freshly placed seats. A camera pan can legitimately leave other seats off screen.
function warm.wallProblem(data,preset)
    local function present(p,model,site)
        if not site or warm.visibilityWarning(p) or GetEntityModel(p)~=tonumber(model) then return false end
        local at=GetEntityCoords(p,false)
        return at and math.abs(at.x-site.x)<1.5 and math.abs(at.y-site.y)<1.5 and math.abs(at.z-site.z)<2
    end
    if not warm.owner or not present(PlayerPedId(),preset.model,warm.owner.site) then return 'absent' end
    for _,row in ipairs(data.lineup or {}) do
        if row.key~=data.wallKey then
            local r=warm.extras[row.key]
            if not r or not present(r.ped,r.model,r.site) then return 'absent' end
        end
    end
    if data.outfit and not data.loadedAppearance then return 'outfit' end
end
function warm.pan()
    local from,to,cam=warm.previous,appliedLens,camera
    warm.previous=nil
    if not from or not to or not cam then return end
    local start,duration=GetGameTimer(),math.max(1,math.min(BMConfig.selector.panMs or 480,1200))
    while cam==camera and opened and inEntry and DoesCamExist(cam) do
        local t=math.min(1,math.max(0,(GetGameTimer()-start)/duration))
        local f=t*t*t*(10-15*t+6*t*t)
        local function lerp(a,b) return a+f*(b-a) end
        local u,v,w=lerp(from.tx,to.tx),lerp(from.ty,to.ty),lerp(from.tz,to.tz)
        SetCamCoord(cam,vector3(u+lerp(from.x*from.distance,to.x*to.distance),
            v+lerp(from.y*from.distance,to.y*to.distance),w),false)
        PointCamAtCoord(cam,vector3(u,v,w))
        SetCamFov(cam,lerp(from.fov or 42,to.fov or 42))
        if t==1 then return end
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
    reply({ok = true, joinCover=VimpIsLoadingScreenShown and VimpIsLoadingScreenShown() or false, settings={maxCharacters=BMConfig.maxCharacters,accent=BMConfig.accent,background=BMConfig.background,
        serverLogo=BMConfig.serverLogo,serverName=BMConfig.serverName,spawnSelector=BMConfig.spawnSelector,combinedSelector=BMConfig.combinedSelector,lastLocation=BMConfig.lastLocation,allowReEdit=BMConfig.allowReEdit,
        showDescription=BMConfig.showDescription,categories=BMConfig.categories}, bodyReady=bodyReady, bodyMode=bodyMode, underwearRemovable=BMConfig.underwearRemovable, fastLoad=BMOutfit and BMOutfit.enabled() and BMConfig.fastLoad==true and type(GetPlayerOutfitNow)=='function' and type(SetPlayerOutfit)=='function', wardrobe=wardrobe, savedPieces=BMConfig.npcPieces, wardrobeError=wardrobeError, presets = BMConfig.presets, spawns = BMConfig.spawns})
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


if BMOutfit then
    BMOutfit.reader,BMOutfit.catalogue=reader,byHash
    BMOutfit.layers,BMOutfit.pairs,BMOutfit.slot=nativeLayer,{},plannedSlot
    BMOutfit.hair,BMOutfit.styles,BMOutfit.index=hairSnapshot,readStyles,slots
end

function reader.useSnapshots()
    return BMOutfit.enabled() and type(GetPlayerOutfitNow)=='function'
end
function reader.loadLook(ped,preset,data,valid)
    reader.ready(ped,tonumber(preset.model))
    local o=BMOutfit.replay(ped,preset,data,valid)
    if not o then return false,'The full character could not load. Your saved outfit is unchanged.' end
    return true,nil,o
end
function reader.restoreSavedLook(p,preset,wear,hair,styles,valid)
    return reader.loadLook(p,preset,{wear=wear,hair=hair,styles=styles},valid)
end
function reader.sceneLook(p,preset,data,loading,same)
    data.loadedAppearance=nil
    local epoch=generation
    local function owns() return staging and generation==epoch and PlayerPedId()==p end
    if same and not loading and not data.reposition then
        local ok,why,intact,layers,hair,styles=BMOutfit.edit(p,preset,data)
        if ok~=nil then return ok,why,intact,layers,hair,styles end
    end
    BMOutfit.clear()
    local ok,why,live=reader.loadLook(p,preset,data,owns)
    if not ok and data.action=='preview' and data.reposition and owns() then
        BMOutfit.report(loading and 'wall' or 'editor',preset,data)
        if loading then
            return true,'Saved clothing unavailable. Preview only.'
        end
        -- Let the player recover from a bad save without committing a fallback.
        live=BMOutfit.capture(p,preset.model,owns)
        if live and owns() then
            data.wear={}
            local hair,styles=BMOutfit.begin(p,preset,data,live)
            return true,'Showing the current outfit. Finish replaces your saved look.',nil,nil,hair,styles
        end
    end
    if not ok or not owns() then return false,why or 'Selection changed.' end
    if loading then data.loadedAppearance=live end
    if data.action=='stage' then
        BMOutfit.staged={ticket=data.ticket,outfit=live}
        BMOutfit.entryComponents={ticket=data.ticket,seen=BMOutfit.stageComponents(live)}
    elseif not loading then
        local hair,styles=BMOutfit.begin(p,preset,data,live)
        return true,nil,nil,nil,hair,styles
    end
    return true
end
local function restoreAppearance(ped,preset)
    local look=currentLook
    if BMConfig.clothingAfterEntry~='external' and BMConfig.clothingAfterEntry~='inventory' then
        local ok,done,msg=pcall(reader.loadLook,ped,preset,look,function()return activeTicket and currentLook==look end)

        if not ok then return false,'Could not restore appearance.' end
        return done,msg
    end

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
                if SetPlayerOutfitPiece(hash,variant,false) then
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
    if opened then TriggerEvent('bm_appearance:interfaceReady') end
    CreateThread(function()
        -- Let the loading resource finish its own fade. A missing listener must never trap the UI.
        for i=1,30 do
            if not opened or not VimpIsLoadingScreenShown or not VimpIsLoadingScreenShown() then break end
            Wait(100)
        end
        reply({ok=opened})
    end)
end)

RegisterNUICallback('characterScene', function(data, reply)
    if not opened or not inEntry or type(data) ~= 'table' or staging then return reply({ok = false}) end
    if warm.loan and not warm.restoreControl(true) then return reply({ok=false,error='Selector control unavailable.'}) end
    local action = data.action

    if action=='body' then
        return reply({ok=bodyReady and shape(PlayerPedId(),data.body)})
    end

    if action=='wearing' then
        local preset=BMConfig.find(BMConfig.presets,data.preset)
        if not preset or GetEntityModel(PlayerPedId())~=tonumber(preset.model) then return reply({ok=false}) end
        return reply({ok=true,layers=wearingNow()})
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
    BMOutfit.issue=nil
    placement = nil
    CreateThread(function()
        local sceneStarted=GetGameTimer()
        local warning,bodyControls,hairProfile,styleProfile,unsupported
        local epoch=generation
        local function prepare()
            local others
            -- A healthy lineup has a fixed owner and one local ped per remaining slot.
            local switching=warm.rosterView and warm.owner and data.wallKey and camera
                and DoesCamExist(camera) and warm.signature==warm.layoutKey(data)
            if switching then
                local owner=warm.owner.key==data.wallKey
                local item=owner and warm.owner or warm.extras[data.wallKey]
                if owner or (item and not item.failed and warm.showExtra(item)) then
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
                elseif data.reposition or not previewSite or previewSite.wall then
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
            -- VI:MP ignores same-model
            -- changes, so leave the damaged instance before requesting it again.
            if warm.rosterView and not pedMenu and sameModel and not warm.checkedInherited then
                warm.checkedInherited=true
                local prefix=preset.group=='Men' and 'man-' or 'woman-'
                local alternate=BMConfig.find(BMConfig.presets,prefix..'casual')
                if not alternate or tonumber(alternate.model)==tonumber(preset.model) then
                    alternate=BMConfig.find(BMConfig.presets,prefix..'sport')
                end
                if alternate and tonumber(alternate.model)~=tonumber(preset.model) and applyPed(alternate) then sameModel=false end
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
                    if others then
                        if not switching then warm.populate(others) end
                        if not warm.dressWall(ped) then return false,'Could not return to the selected character.' end
                    end
                end
            end
            if BMConfig.clothingAfterEntry=='inventory' then
                data.wear=BMConfig.cosmeticChoices(data.wear)
            end
            local dressed,why,blocked,layers,hair,styles=reader.sceneLook(ped,preset,data,action=='stage' or warm.rosterView,sameModel)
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
            if data.loadedAppearance and action=='stage' then
                local target=data.loadedAppearance
                local ready=BMOutfit.checkSpawn(ped,preset,{outfit=target,wear=data.wear},
                    function() return staging and opened and inEntry end,BMOutfit.stageComponents(target))
                if not ready then
                    BMOutfit.staged=nil
                    return false,'The full appearance could not be restored. Your saved outfit is unchanged.'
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
        end
        local function current()
            return opened and inEntry and staging and generation==epoch and warm.rosterView and not pedMenu
        end
        local function attempt()
            local ran,success,problem,unchanged,conflict=pcall(prepare)
            if warm.loan then warm.restoreControl() end
            local fresh=warm.loadingRoster
            if fresh then warm.reveal() ClearFocus() end
            local reason
            if current() and data.wallKey and BMConfig.selector and not warm.loan then
                if not ran or not success then reason='failed'
                elseif fresh then
                    Wait(550)
                    if current() then
                        pcall(warm.recoverPreview,PlayerPedId(),tonumber(preset.model),current)
                        local checked,result=pcall(warm.wallProblem,data,preset)
                        if checked then reason=result end
                    end
                end
            end
            return ran,success,problem,unchanged,conflict,reason
        end
        local ran,success,problem,unchanged,conflict,reason=attempt()
        if reason and current() then
            TriggerServerEvent('bm_appearance:wallRetry',reason)
            -- Repeat the close and reopen sequence without opening an editor or changing slots.
            clearCamera()
            Wait(1250)
            if current() then
                warm.checkedInherited=nil
                destination=BMConfig.selector
                data.reposition,data.loadedAppearance=true,nil
                warning,bodyControls,hairProfile,styleProfile,unsupported=nil,nil,nil,nil,nil
                BMOutfit.issue=nil
                ran,success,problem,unchanged,conflict,reason=attempt()
                TriggerServerEvent('bm_appearance:wallRetry',reason or 'ready')
                if reason=='absent' then success,problem=false,'Preview unavailable. Select the character to try again.' end
            else
                success,problem=false,'Selection changed.'
            end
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
        if not ran or not success then
            BMOutfit.report(warm.rosterView and 'wall' or action=='stage' and 'stage' or 'editor',preset,data,not ran and 'exception' or nil)
        end
        if not ran then
            print(('[bm_appearance] Character scene failed: %s'):format(success))
            reply({ok = false, error = 'VI:MP could not prepare the character scene.'})
        else
            reply({ok = success == true, stopRetry=not success and not unchanged, editFailed=not success and not data.reposition and not warm.rosterView, warning=warning, unsupported=unsupported, hair=hairProfile, styles=styleProfile, layerConflict=conflict, appliedWear=success and action=='preview' and data.wear or nil, bodyControls=bodyControls, unchanged=unchanged, error = not success and problem or nil})
        end
    end)
end)

RegisterNUICallback('characterRequest', function(data, reply)
    if not opened or type(data) ~= 'table' or pending then
        return reply({ok = false, error = 'A character request is already in progress.'})
    end
    if pedMenu and ((data.action~='bmBuy' and data.action~='bmSet' and data.action~='pedSave')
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
        (action=='appearance' or action=='create' or action=='pedSave') then
        local preset=BMConfig.find(BMConfig.presets,data.preset)
        local ped=PlayerPedId()
        CreateThread(function()
            local ok,o=pcall(BMOutfit.forSave,ped,preset and preset.model,data)
            if not pending or pending.id~=request then return end
            if (not ok or not o) and BMConfig.fastLoad==true then
                pending=nil
                if preset then BMOutfit.report('save',preset,data,ok and 'invalid' or 'exception') end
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
                    if ran and ok and (result=='snapshot' or result=='pieces') and bodyReady and look.body then shape(ped,look.body) end
                    if not ran or ok==false then BMOutfit.report('spawn',preset,look,not ran and 'exception' or nil)
                    end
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

        if valid and not loading and faded then return end
        if tick >= 4 and tick < 40 and collision and loading and not attempted then
            attempted = true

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
        local staged=BMOutfit.staged
        if staged and staged.ticket==ticket and not currentLook.outfit and BMOutfit.enabled() then
            currentLook.outfit=staged.outfit
        end
        BMOutfit.staged=nil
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
    warm.restoreControl(true)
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
RegisterCommand('bmreport',function()
    local ped=PlayerPedId()
    local model=('%016X'):format(GetEntityModel(ped))
    local parts=reader.outfit() or {}
    local item,variant,slot='-','-','-'
    for _,part in ipairs(parts) do
        local category=('%08X'):format(wornSlot(part))
        if category=='1B3E549C' or (item=='-' and BMConfig.removable[category]) then
            slot,item,variant=category,('%08X'):format(part.hash),('%08X'):format(part.variant or 0)
        end
    end
    TriggerServerEvent('bm_appearance:fault','visual',model,slot,item,variant,'reported')
end,false)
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
        BMOutfit.clear()
    end
})
end
