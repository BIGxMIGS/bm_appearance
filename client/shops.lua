local shops,settings=BMStores,BMConfig.retail
local markers={}
local cooldown=0
local function counter()
    if GetGameTimer()<cooldown or not shops.canBrowse or not shops.canBrowse() or GetIsLoadingScreenActive() then return end
    local actor=PlayerPedId()
    if actor==0 or not DoesEntityExist(actor) or IsEntityDead(actor) or IsPedInAnyVehicle(actor,false,false,false) then return end
    return shops.nearest(GetEntityCoords(actor,false))
end
local function use()
    if counter() then
        cooldown=GetGameTimer()+1250
        SendNUIMessage({type='bmDesk',visible=false})
        TriggerServerEvent('bm_appearance:openDesk')
    end
end
RegisterCommand('bmUseDesk',use,false)
if RegisterKeyMapping then
    RegisterKeyMapping('bmUseDesk','Browse shop counter','keyboard','E')
elseif RegisterRawKeymap then RegisterRawKeymap('bmDeskE',use,function()end,69) end
RegisterNUICallback('bmCapabilities',function(_,respond)
    respond({ok=true,zones=shops.data.zones,inkFinish=shops.data.inkFinish,hidden=settings.hiddenSliders,
        reviews=shops.reviews,conflicts=settings.conflicts})
end)
RegisterNetEvent('bm_appearance:desks',function(points,rooms)
    if type(points)=='table' and type(rooms)=='table' then settings.rooms,settings.desks=rooms,points end
end)
local function remove(id)
    local handle=markers[id]
    if DoesBlipExist(handle) then RemoveBlip(Citizen.PointerValueIntInitialized(handle)) end
    if not DoesBlipExist(handle) then markers[id]=nil end
end
local function nearby(position)
    local entries={}
    for _,site in ipairs(shops.sites) do
        entries[#entries+1]={site=site,distance=(site.x-position.x)^2+(site.y-position.y)^2}
    end
    table.sort(entries,function(a,b)return a.distance<b.distance end)
    local wanted={}
    for i=1,math.min(#entries,settings.nearbyBlipLimit) do
        local site=entries[i].site
        wanted[site.id]=site
    end
    local count=0
    for id,h in pairs(markers) do
        if not wanted[id] or not DoesBlipExist(h) then remove(id) end
        if markers[id] then count=count+1 end
    end
    for id,site in pairs(wanted) do
        if not markers[id] and count<settings.nearbyBlipLimit then
            local kind=site.kind or (site.stock=='ink' and 'ink' or 'clothing')
            local icon=settings.blipStyles[kind] or settings.blipStyles.clothing or settings.blipStyle
            local h=BlipAddForCoords(icon,site.x,site.y,site.z)
            if h and h~=0 and DoesBlipExist(h) then
                markers[id],count=h,count+1
                if SetBlipSprite and settings.sprites[kind] then pcall(SetBlipSprite,h,settings.sprites[kind],true) end
            end
        end
    end
end
local function cleanup(name)
    if name==GetCurrentResourceName() then
        for id in pairs(markers) do pcall(remove,id) end
    end
end
AddEventHandler('onResourceStop',cleanup)
AddEventHandler('onClientResourceStop',cleanup)
CreateThread(function()
    local nextRefresh=GetGameTimer()+2500
    local initialized,showing=false,false
    local enabled=settings.blips and BlipAddForCoords and RemoveBlip and DoesBlipExist and Citizen and Citizen.PointerValueIntInitialized
    while true do
        local site,_,room=counter()
        if site or showing then
            SendNUIMessage({type='bmDesk',visible=site~=nil,title=site and site.name,kind=site and site.kind,room=room})
            showing=site~=nil
        end
        if GetGameTimer()>=nextRefresh then
            if not initialized then
                TriggerServerEvent('bm_appearance:getDesks')
                initialized=true
            end
            local p=PlayerPedId()
            if enabled and p~=0 and DoesEntityExist(p) and not GetIsLoadingScreenActive() then
                enabled=pcall(nearby,GetEntityCoords(p,false))
            end
            nextRefresh=GetGameTimer()+10000
        end
        Wait(site and 80 or 240)
    end
end)
