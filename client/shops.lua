local S,C=BMStores,BMConfig.retail
function S.report()
    local caps={}
    for _,name in ipairs({'GetPlayerOutfit','SetPlayerOutfitPiece','SetPlayerOutfitItem','GetPedBodyControls','SetPedBodyShape','JdmActiveRead','JdmLookReport','GetPlayerOutfitRefs','SetPlayerOutfitRefs','BlipAddForCoords','SetBlipSprite'}) do
        caps[name]=type(_G[name])=='function'
    end
    return caps
end
RegisterNUICallback('bmCapabilities',function(_,reply)
    reply({ok=true,functions=BMConfig.debug and S.report() or {},zones=S.data.zones,inkFinish=S.data.inkFinish,hidden=C.hiddenSliders,reviews=S.reviews,conflicts=C.conflicts})
end)
if BMConfig.debug then
RegisterCommand('bmcheck',function() print('[BM client] '..json.encode(S.report())) end,false)
RegisterCommand('bmpoint',function()
    local p=GetEntityCoords(PlayerPedId(),false)
    local s=S.nearest(p)
    print(('[BM survey] %s {x=%.3f,y=%.3f,z=%.3f,radius=2}'):format(s and s.id or 'outside',p.x,p.y,p.z))
end,false)
end
RegisterNetEvent('bm_appearance:desks',function(desks,rooms)
    if type(desks)=='table' and type(rooms)=='table' then C.desks,C.rooms=desks,rooms end
end)
local untilTime=0
local function nearDesk()
    if S.surveying or not S.canBrowse or not S.canBrowse() or GetGameTimer()<untilTime or GetIsLoadingScreenActive() then return end
    local ped=PlayerPedId()
    if not ped or ped==0 or not DoesEntityExist(ped) or IsEntityDead(ped) or IsPedInAnyVehicle(ped,false,false,false) then return end
    return S.nearest(GetEntityCoords(ped,false))
end
local function interact()
    if not nearDesk() then return end
    untilTime=GetGameTimer()+1250
    SendNUIMessage({type='bmDesk',visible=false})
    TriggerServerEvent('bm_appearance:openDesk')
end
RegisterCommand('bmUseDesk',interact,false)
if RegisterKeyMapping then RegisterKeyMapping('bmUseDesk','Browse shop counter','keyboard','E')
elseif RegisterRawKeymap then RegisterRawKeymap('bmDeskE',interact,function()end,0x45) end
CreateThread(function()
    local shown=false
    while true do
        local s,_,room=nearDesk()
        if s then
            SendNUIMessage({type='bmDesk',visible=true,title=s.name,kind=s.kind,room=room})
            shown=true
        elseif shown then
            SendNUIMessage({type='bmDesk',visible=false})
            shown=false
        end
        Wait(s and 45 or 240)
    end
end)
local active={}
local function remove(id,handle)
    if DoesBlipExist(handle) then RemoveBlip(Citizen.PointerValueIntInitialized(handle)) end
    if not DoesBlipExist(handle) then active[id]=nil end
end
local function refresh(v)
    local sorted={}
    for _,s in ipairs(S.sites) do sorted[#sorted+1]={s=s,d=(v.x-s.x)^2+(v.y-s.y)^2} end
    table.sort(sorted,function(a,b)return a.d<b.d end)
    local wanted={}
    for i=1,math.min(#sorted,C.nearbyBlipLimit) do wanted[sorted[i].s.id]=sorted[i].s end
    for id,h in pairs(active) do if not wanted[id] then remove(id,h) end end
    local n=0
    for _ in pairs(active) do n=n+1 end
    for id,s in pairs(wanted) do
        if active[id] and not DoesBlipExist(active[id]) then active[id]=nil;n=n-1 end
        if not active[id] and n<C.nearbyBlipLimit then
            local kind=s.kind or (s.stock=='ink' and 'ink' or 'clothing')
            local h=BlipAddForCoords(C.blipStyles[kind] or C.blipStyles.clothing or C.blipStyle,s.x,s.y,s.z)
            if h and h~=0 and DoesBlipExist(h) then
                active[id]=h
                n=n+1
                local sprite=C.sprites[kind]
                if sprite and SetBlipSprite then pcall(SetBlipSprite,h,sprite,true) end
            end
        end
    end
end
AddEventHandler('onResourceStop',function(name)
    if name==GetCurrentResourceName() then for id,h in pairs(active) do pcall(remove,id,h) end end
end)
CreateThread(function()
    Wait(2500)
    TriggerServerEvent('bm_appearance:getDesks')
    local stamp=0
    local blips=C.blips and BlipAddForCoords and DoesBlipExist and RemoveBlip and Citizen and Citizen.PointerValueIntInitialized
    while true do
        Wait(900)
        local ped=PlayerPedId()
        if ped and ped~=0 and DoesEntityExist(ped) and not GetIsLoadingScreenActive() then
            local v=GetEntityCoords(ped,false)
            if v and v.x then
                if blips and GetGameTimer()>stamp then
                    stamp=GetGameTimer()+10000
                    if not pcall(refresh,v) then blips=false; print('[BM] Map markers unavailable') end
                end
            end
        end
    end
end)

if not BMConfig.debug then return end
local survey,serial=nil,0
local function ready()
    local ped=PlayerPedId()
    if S.canBrowse and S.canBrowse() and ped and ped~=0 and DoesEntityExist(ped)
        and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped,false,false,false) and not GetIsLoadingScreenActive() then return ped end
end
local function panel(text)
    if not survey then return end
    if text then survey.message=text end
    SendNUIMessage({type='bmSurvey',index=survey.index,cursor=survey.cursor,busy=survey.pending~=nil,
        message=survey.message,done=survey.done})
end
local function close()
    if not survey or survey.pending then return end
    if survey.cursor then SetNuiFocus(false,false) end
    survey=nil
    S.surveying=false
    SendNUIMessage({type='bmSurvey',closed=true})
end
local function toggle()
    if not survey or survey.pending then return end
    survey.cursor=not survey.cursor
    SetNuiFocus(survey.cursor,survey.cursor)
    panel()
end
RegisterNetEvent('bm_appearance:surveyStart',function(desks)
    if survey then return close() end
    if not ready() then return SendNUIMessage({type='creatorHint',message='Select a character and stand on foot first.'}) end
    local done,first={},nil
    for i,s in ipairs(S.sites) do
        if desks[s.id] then done[s.id]=true elseif not first then first=i end
    end
    S.surveying=true
    survey={index=first or 1,done=done,cursor=true}
    SetNuiFocus(true,true)
    SendNUIMessage({type='bmDesk',visible=false})
    SendNUIMessage({type='bmSurveyList',sites=S.sites})
    panel('Select a shop and choose Go to selected.')
end)
local function action(name,index)
    if not survey or survey.pending then return end
    if name=='close' then return close() end
    if name=='cursor' then return toggle() end
    index=index or survey.index
    if not S.sites[index] then return end
    if name=='select' then survey.index=index;return panel('Selected. Travel or save your current position.') end
    local ped=ready()
    if not ped then return panel('Stand on foot in the main world.') end
    local v=GetEntityCoords(ped,false)
    serial=serial+1
    local token=serial
    survey.pending=token
    panel(name=='go' and 'Preparing travel…' or 'Checking position and saving…')
    TriggerServerEvent('bm_appearance:surveyAction',token,name,index,{x=v.x,y=v.y,z=v.z})
    SetTimeout(6000,function()
        if survey and survey.pending==token then survey.pending=nil;panel('No confirmation. Stayed here. Retry to confirm.') end
    end)
end
RegisterNUICallback('bmSurvey',function(data,reply)
    action(data.action,tonumber(data.index));reply({ok=true})
end)
RegisterCommand('bmSurveyCursor',toggle,false)
RegisterCommand('bmSurveyNext',function() action('advance') end,false)
if RegisterKeyMapping then
    RegisterKeyMapping('bmSurveyCursor','Shop survey · cursor','keyboard','NUMPAD4')
    RegisterKeyMapping('bmSurveyNext','Shop survey · save and next','keyboard','NUMPAD6')
end
local frozen,origin
local function release(revert)
    if frozen then
        if DoesEntityExist(frozen) then
            if revert and PlayerPedId()==frozen then pcall(SetEntityCoordsNoOffset,frozen,origin,false,false,false,-1.0) end
            FreezeEntityPosition(frozen,false)
        end
        frozen=nil
        ClearFocus()
    end
end
local function travel(ped,s)
    local at=vector3(s.x,s.y,s.z)
    origin=GetEntityCoords(ped,false)
    frozen=ped
    FreezeEntityPosition(ped,true)
    SetFocusPosAndVel(at,vector3(0,0,0))
    RequestCollisionAtCoord(at)
    SetEntityCoordsNoOffset(ped,at,false,false,false,-1.0)
    local deadline=GetGameTimer()+6500
    repeat
        Wait(75)
        if ready()~=ped then return false end
        RequestCollisionAtCoord(at)
        local v=GetEntityCoords(ped,false)
        if (v.x-s.x)^2+(v.y-s.y)^2+(v.z-s.z)^2<9 and HasCollisionLoadedAroundEntity(ped) then return true end
    until GetGameTimer()>deadline
    return false
end
RegisterNetEvent('bm_appearance:surveyAnswer',function(token,err,target,saved)
    if not survey or survey.pending~=token then return end
    survey.pending=nil
    if err~='' then return panel(err) end
    if saved then survey.done[S.sites[survey.index].id]=true end
    if target==0 then return panel('Counter saved · '..S.sites[survey.index].name) end
    local ped=ready()
    if not ped or not S.sites[target] then return panel('Travel stopped. Check player state.') end
    survey.pending='travel'
    if survey.cursor then SetNuiFocus(false,false);survey.cursor=false end
    panel((saved and 'Saved · ' or '')..'Travelling to '..S.sites[target].name)
    CreateThread(function()
        local ok,reached=pcall(travel,ped,S.sites[target])
        release(not ok or not reached)
        if not survey then return end
        survey.pending=nil
        if ok and reached then
            survey.index=target
            panel('Walk to the till. Numpad 6 saves and advances.')
        else panel('Could not load destination. Retry with Go to selected.') end
    end)
end)
AddEventHandler('onResourceStop',function(name)
    if name==GetCurrentResourceName() then release(true);if survey then survey.pending=nil;close() end end
end)
CreateThread(function()
    while true do
        Wait(400)
        if survey and not survey.pending and not S.canBrowse() then close() end
    end
end)
