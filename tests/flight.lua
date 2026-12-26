local handlers,queue={},{}
local mode,cam,render,clock,launched,closed='normal',false,false,0,0,0
function AddEventHandler(k,fn) handlers[k]=fn end
RegisterCommand=AddEventHandler
function GetInvokingResource() return 'bm_appearance' end
function GetCurrentResourceName() return 'bm_appearance' end
function CreateThread(fn) table.insert(queue,coroutine.create(fn)) end
function Wait() clock=clock+32 coroutine.yield() end
function GetGameTimer() return clock end
function PlayerPedId() return 8 end
function DoesEntityExist() return true end
function GetInteriorFromEntity() return mode=='inside' and 9 or 0 end
function IsPedInAnyVehicle() return false end
function HasCollisionLoadedAroundEntity() return true end
function vector3(x,y,z) return {x=x,y=y,z=z} end
function GetEntityCoords() return vector3(0,0,mode=='teleport' and 100 or 0) end
function GetEntityForwardVector() return vector3(0,1,0) end
function CreateCamera() launched=launched+1 cam=true return 1 end
function DoesCamExist() return cam end
function IsCamActive() return cam end
function SetCamCoord(_,v) if mode=='error' then error('lost lens') end height=v.z end
function PointCamAtCoord() end
function SetCamFov() end
function SetCamActive() end
function RenderScriptCams(v) render=v end
function DestroyCam() cam=false closed=closed+1 end
dofile('config.lua')
dofile('client/arrival.lua')
local function step()
    for _,co in ipairs(queue) do if coroutine.status(co)~='dead' then assert(coroutine.resume(co)) end end
end
local function enter()
    BMConfig.beginArrival()
    step()
end
local function logout() BMConfig.endArrival() end

assert(#queue==0)
enter()
assert(render and height>300)
enter()
for i=1,180 do step() end
assert(not cam and not render and launched==1 and height<2.2)
logout()
mode='inside' enter() assert(launched==1)
for _,v in ipairs({'error','teleport','skip','stop','logout'}) do
    logout() mode='normal' enter() assert(render)
    mode=v
    if v=='skip' then handlers.skiparrival() elseif v=='stop' then handlers.onClientResourceStop('bm_appearance') elseif v=='logout' then logout() end
    step() assert(not render and not cam,v)
end
assert(closed==launched)
print('Flight, duplicate entry, interior, error, move, skip, stop and logout passed')

mode='normal'
local wall=BMConfig.selector
assert(wall.x==-635 and wall.y==329.5 and wall.z==3.1 and wall.scenario==0x095F69FC)
assert(BMConfig.room.interior and BMConfig.room.x==1.373)
local focus,ended,done,last
function SetFocusPosAndVel(v) focus=v end
function SetCamCoord(_,v) last=v end
local function depart()
    cam=true
    CreateThread(function()
        done=BMConfig.departWall(1,wall,BMConfig.spawns[1],
          {tx=wall.x,ty=wall.y,tz=4,x=-1,y=0,distance=2},function()return true end,function()ended=true end)
    end)
    step()
end
depart()
assert(last.x==wall.x-2 and not ended)
for i=1,150 do step() end
assert(done and ended and focus.x==BMConfig.spawns[1].x and last.z>300)
ended=nil
depart()
handlers.skiparrival()
step()
assert(done==false)
print('Wall, separate studio, lift, destination and interrupted departure passed')
