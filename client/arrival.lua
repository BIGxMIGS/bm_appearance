-- Presentation only. BM Appearance has already validated the ticket and placed the player.
BMConfig.arrival = BMConfig.arrival or {enabled=false}
local Arrival = BMConfig.arrival
local active, played
local function stop(flight, ease)
    if not flight or active ~= flight then return end
    active = nil
    if flight.cam then
        local ok, current = pcall(IsCamActive, flight.cam)
        if flight.render and (not ok or current) then
            pcall(RenderScriptCams,false,ease==true,ease and Arrival.blend or 0,true,false,0)
        end
        pcall(DestroyCam,flight.cam,false)
    end
end

local function smooth(x)
    x = math.min(1,math.max(0,x))
    return x*x*(3-2*x)
end

-- Keep the existing preview camera until the validated destination is streamed.
local departing
function BMConfig.departWall(cam,site,dest,lens,valid,releasePose)
    if not lens or not DoesCamExist(cam) or (Arrival.skipInteriors and dest.interior) then return false end
    local trip={}
    departing=trip
    local rise=math.max(500,math.min(3000,Arrival.liftMs or 1550))
    local travel=math.max(500,math.min(4000,Arrival.travelMs or 2100))
    local h=math.max(60,math.min(600,Arrival.altitude))
    local start=GetGameTimer()
    local function mix(a,b,t) return a+(b-a)*t end
    repeat
        if departing~=trip or not valid() or not DoesCamExist(cam) then return false end
        local ms=GetGameTimer()-start
        if ms<0 then return false end
        local a,b=smooth(ms/rise),smooth((ms-rise)/travel)
        local x,y,z=mix(site.x,dest.x,b),mix(site.y,dest.y,b),mix(site.z,dest.z or site.z,b)
        local tx,ty=mix(lens.tx,x,a),mix(lens.ty,y,a)
        local aim=mix(lens.tz,z+1.12,a)
        local d=mix(lens.distance,32.25,a)
        local heading=dest.heading or 0
        local dx=mix(lens.x*d,math.sin(heading)*32.25-math.cos(heading)*12,b)
        local dy=mix(lens.y*d,-math.cos(heading)*32.25-math.sin(heading)*12,b)
        SetCamCoord(cam,vector3(tx+dx,ty+dy,mix(lens.tz,z+h+2.1,a*a)),false)
        PointCamAtCoord(cam,vector3(tx,ty,aim))
        SetCamFov(cam,mix(lens.fov or 42,54,a))
        if a==1 then
            if releasePose then releasePose() releasePose=nil end
            SetFocusPosAndVel(vector3(x,y,z),vector3(0,0,0))
        end
        if ms>=rise+travel then break end
        Wait(0)
    until false
    departing=nil
    return true
end

local function fly(f)
    local ped = PlayerPedId()
    if not ped or ped==0 or not DoesEntityExist(ped) then return end
    if Arrival.skipInteriors and GetInteriorFromEntity and (GetInteriorFromEntity(ped) or 0) ~= 0 then return end
    if not HasCollisionLoadedAroundEntity(ped) or IsPedInAnyVehicle(ped,false,false,false) then return end
    local origin = GetEntityCoords(ped,false)
    local duration = math.max(1500,math.min(8000,Arrival.duration))
    local height = math.max(60,math.min(600,Arrival.altitude))
    local function position(t)
        local p = GetEntityCoords(ped,false)
        if (p.x-origin.x)^2+(p.y-origin.y)^2+(p.z-origin.z)^2>16 then return false end
        local forward = GetEntityForwardVector(ped)
        -- Ease through a wide establishing view, a neighbourhood view and the shoulder.
        local a,b,c = smooth(t/.37),smooth((t-.42)/.36),smooth((t-.72)/.28)
        local altitude = height*(1-.76*a)*(1-.94*b)*(1-c)+2.1
        local distance = (1-a)*24+(1-b)*5+3.25
        local lateral = 12*(1-a)+.32*c
        local lens = vector3(p.x-forward.x*distance-forward.y*lateral,p.y-forward.y*distance+forward.x*lateral,p.z+altitude)
        if not f.cam then
            local cam = CreateCamera('DEFAULT_SCRIPTED_CAMERA',false)
            if not cam or cam==0 or not DoesCamExist(cam) then return false end
            f.cam=cam
        end
        SetCamCoord(f.cam,lens,false)
        PointCamAtCoord(f.cam,vector3(p.x+forward.x*c,p.y+forward.y*c,p.z+1.12))
        SetCamFov(f.cam,54-10*a+9*c)
        return true
    end
    if not position(0) then return end
    SetCamActive(f.cam,true)
    f.render=true
    RenderScriptCams(true,false,0,true,false,0)
    local start = GetGameTimer()
    while active==f do
        Wait(0)
        if active~=f or PlayerPedId()~=ped or not DoesEntityExist(ped) or not DoesCamExist(f.cam)
           or not IsCamActive(f.cam) or IsPedInAnyVehicle(ped,false,false,false) then return end
        local elapsed = GetGameTimer()-start
        if elapsed < 0 or not position(math.min(1,elapsed/duration)) then return end
        if elapsed>=duration then return true end
    end
end

function BMConfig.arrivalActive() return active~=nil end
function BMConfig.beginArrival()
    if played or not Arrival.enabled then return end
    played=true
    local f={}
    active=f
    CreateThread(function()
        if active~=f then return end
        local ok,done=pcall(fly,f)
        stop(f,ok and done)
        if not ok and Arrival.debug then print('[bm_appearance] '..tostring(done)) end
    end)
end
function BMConfig.endArrival()
    departing=nil
    stop(active,false)
    played=nil
end
AddEventHandler('onClientResourceStop',function(name)
    if name==GetCurrentResourceName() then BMConfig.endArrival() end
end)
RegisterCommand('skiparrival',function() departing=nil stop(active,false) end,false)
