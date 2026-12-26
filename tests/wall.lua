dofile('config.lua')
local file=assert(io.open('client/main.lua'))
local src=file:read('a')
file:close()
local scene=assert(src:match('(warm.extras={}.-)local function probeBody'))
local poses=assert(src:match('(function warm.stopLean.-)local function posePreview'))
local jobs,actors,lean={}, {}, {}
local n,time=10,0
local target
function PlayerPedId() return 1 end
function GetGameTimer()return time end
function Wait(ms) time=time+math.max(16,ms) local fn=table.remove(jobs,1) if fn then fn() end end
function CreateThread(fn) jobs[#jobs+1]=fn end
function CreatePed(_,model)n=n+1 actors[n]=tonumber(model) return n end
function DeletePed(id) assert(id~=1) actors[id]=nil end
function GetEntityModel(id)return actors[id] end
function DoesEntityExist(id)return actors[id]~=nil end
function TaskStartScenarioInPlaceHash(id,hash) assert(hash==BMConfig.selector.scenario) lean[id]=true end
function vector3(x,y,z)return {x=x,y=y,z=z} end
function PointCamAtCoord(_,v)target=v end
function DoesCamExist()return true end
function noop()end
SetEntityHeading,FreezeEntityPosition,SetEntityCoordsNoOffset,SetCamCoord,SetCamFov=noop,noop,noop,noop,noop
ClearPedTasksImmediately=noop
BMConfig.find=function(t,id)for _,x in ipairs(t) do if x.id==id then return x end end end
local warm=assert(load([[
local warm={visibilityWarning=noop}
local shape,freePose=noop,noop
local opened,inEntry,camera=true,true,1
local appliedLens={tx=30,ty=20,tz=5,x=1,y=0,distance=3}
local previewSite=BMConfig.selector
previewSite.wall=true
]]..poses..scene..' return warm'))()
local request={lineup={},wallKey='3'}
for i=1,5 do request.lineup[i]={key=tostring(i),preset=BMConfig.presets[i].id} end
local seat,rest=warm.arrange(request)
warm.populate(rest)
warm.startLean(1)
assert(n==14 and lean[1] and seat.y==warm.wallSite(3).y)
for _,x in pairs(warm.extras) do assert(lean[x.ped] and x.site.y~=seat.y) end
warm.previous={tx=10,ty=10,tz=4,x=0,y=1,distance=2}
warm.pan()
assert(target.x==30 and target.y==20 and target.z==5 and n==14)
warm.clearWall()
assert(not next(actors))
print('Five wall seats, independent lean poses, pan endpoint and cleanup passed')
