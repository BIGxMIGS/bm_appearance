-- One flight per character. The selector owns the departure camera, this
-- module owns the descent camera and never deletes the selector's handle.
local cfg=BMConfig.arrival or {}
local trip,used
local function ease(x)
    x=math.min(1,math.max(0,x))
    return x*x*x*(10+x*(6*x-15))
end
local function mix(a,b,t) return a+(b-a)*t end
local function altitude() return math.max(60,math.min(cfg.altitude or 350,600)) end
local function draw(camera,x,y,z,u,v,w,fov)
    SetCamCoord(camera,vector3(x,y,z),false)
    PointCamAtCoord(camera,vector3(u,v,w))
    SetCamFov(camera,fov)
end
local function finish(t,land)
    if not t or trip~=t then return end
    trip=nil
    if t.handle then
        local ok,active=pcall(IsCamActive,t.handle)
        if t.rendering and (not ok or active) then
            pcall(RenderScriptCams,false,land,land and (cfg.blend or 0) or 0,true,false,0)
        end
        pcall(DestroyCam,t.handle,false)
    end
    if t.focus and ClearFocus then pcall(ClearFocus) end
end
local function animate(t,length,frame)
    local start=GetGameTimer()
    while trip==t do
        local elapsed=GetGameTimer()-start
        if elapsed<0 or not frame(math.min(length,elapsed)) then return false end
        if elapsed>=length then return true end
        Wait(0)
    end
    return false
end
function BMConfig.departWall(cam,wall,to,lens,valid,release)
    if not lens or not wall or not to or (cfg.skipInteriors and to.interior) then return false end
    finish(trip,false)
    local t={}
    trip=t
    local lift=math.max(500,math.min(cfg.liftMs or 1550,3000))
    local across=math.max(500,math.min(cfg.travelMs or 2100,4000))
    local heading=to.heading or 0
    local dx=32.25*math.sin(heading)-12*math.cos(heading)
    local dy=-32.25*math.cos(heading)-12*math.sin(heading)
    local ok,done=pcall(animate,t,lift+across,function(ms)
        if not valid() or not DoesCamExist(cam) then return false end
        local rise,pan=ease(ms/lift),ease((ms-lift)/across)
        local x=mix(wall.x,to.x,pan)
        local y=mix(wall.y,to.y,pan)
        local z=mix(wall.z,to.z or wall.z,pan)
        local u,v=mix(lens.tx,x,rise),mix(lens.ty,y,rise)
        local distance=mix(lens.distance,32.25,rise)
        draw(cam,u+mix(lens.x*distance,dx,pan),v+mix(lens.y*distance,dy,pan),
            mix(lens.tz,z+altitude()+2.1,rise),u,v,mix(lens.tz,z+1.12,rise),mix(lens.fov or 42,54,rise))
        if ms>=lift then
            if release then release() release=nil end
            t.focus=true
            SetFocusPosAndVel(vector3(x,y,z),vector3(0,0,0))
            if pan>.8 and RequestCollisionAtCoord then RequestCollisionAtCoord(vector3(to.x,to.y,to.z or z)) end
        end
        return true
    end)
    if ok and done then t.focus=false end
    finish(t,false)
    return ok and done or false
end
function BMConfig.arrivalActive() return trip~=nil end
function BMConfig.endArrival() finish(trip,false) used=nil end
function BMConfig.beginArrival()
    if used or not cfg.enabled then return end
    local t={}
    trip,used=t,true
    CreateThread(function()
        if trip~=t then return end
        local ok,land=pcall(function()
            local p=PlayerPedId()
            if not p or p==0 or not DoesEntityExist(p) or not HasCollisionLoadedAroundEntity(p) then return false end
            if cfg.skipInteriors and GetInteriorFromEntity and (GetInteriorFromEntity(p) or 0)~=0 then return false end
            local start=GetEntityCoords(p,false)
            local duration=math.max(1500,math.min(8000,cfg.duration or 4300))
            return animate(t,duration,function(ms)
                if PlayerPedId()~=p or not DoesEntityExist(p) or IsPedInAnyVehicle(p,false,false,false) then return false end
                local pos=GetEntityCoords(p,false)
                if (pos.x-start.x)^2+(pos.y-start.y)^2+(pos.z-start.z)^2>16 then return false end
                if not t.handle then
                    local h=CreateCamera('DEFAULT_SCRIPTED_CAMERA',false)
                    if not h or h==0 then return false end
                    t.handle=h
                end
                if not DoesCamExist(t.handle) or t.rendering and not IsCamActive(t.handle) then return false end
                local forward=GetEntityForwardVector(p)
                local progress=ms/duration
                local wide,near,shoulder=ease(progress/.41),ease((progress-.39)/.4),ease((progress-.73)/.27)
                local back=32.25-24*wide-5*near
                local side=12*(1-wide)+.32*shoulder
                local height=altitude()*(1-.78*wide)*(1-.93*near)*(1-shoulder)
                draw(t.handle,pos.x-back*forward.x-side*forward.y,pos.y-back*forward.y+side*forward.x,
                    pos.z+2.1+height,pos.x+shoulder*forward.x,pos.y+shoulder*forward.y,pos.z+1.12,54-10*wide+9*shoulder)
                if not t.rendering then
                    SetCamActive(t.handle,true)
                    t.rendering=true
                    RenderScriptCams(true,false,0,true,false,0)
                end
                return true
            end)
        end)
        finish(t,ok and land or false)
    end)
end
RegisterCommand('skiparrival',function() finish(trip,false) end,false)
AddEventHandler('onClientResourceStop',function(resource)
    if resource==GetCurrentResourceName() then BMConfig.endArrival() end
end)
