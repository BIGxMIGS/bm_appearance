dofile('config.lua')
local file=assert(io.open('client/main.lua'))
local src=file:read('a')
file:close()
local scene=assert(src:match('(warm.extras={}.-)local function probeBody'))
local poses=assert(src:match('(function warm.stopLean.-)local function posePreview'))
local jobs,actors,lean={}, {}, {}
local n,time=10,0
local target
local controlled=1
function PlayerPedId() return controlled end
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
local warm={visibilityWarning=noop,rosterView=true,loadingRoster=true}
local staging,hold=true,noop
local shape,freePose=noop,noop
local opened,inEntry,camera=true,true,1
local appliedLens={tx=30,ty=20,tz=5,x=1,y=0,distance=3}
local previewSite=BMConfig.selector
previewSite.wall=true
]]..poses..scene..' return warm'))()
local request={lineup={},wallKey='3'}
for i=1,5 do request.lineup[i]={key=tostring(i),preset=BMConfig.presets[i==2 and 1 or i].id} end
local seat,rest=warm.arrange(request)
warm.populate(rest)
warm.startLean(1)
assert(n==14 and lean[1] and seat.y==warm.wallSite(3).y)
for _,x in pairs(warm.extras) do assert(lean[x.ped] and x.site.y~=seat.y) end
warm.previous={tx=10,ty=10,tz=4,x=0,y=1,distance=2}
warm.pan()
assert(target.x==30 and target.y==20 and target.z==5 and n==14)
-- Distinct outfits even when two slots share a model. No transfers on a second pan.
actors[1]=42
function GetPlayerIndex() return 0 end
local transfers,seen,events=0,{},{}
Citizen={InvokeNative=function(hash,index,p,a,b,c)
    assert(hash==0x0AB768C90340657C and index==0 and a and not b and not c)
    assert(actors[p] and (p==1 or controlled==1))
    transfers=transfers+1
    controlled=p
end}
function TriggerServerEvent(name,seat,status)
    assert(name=='bm_appearance:wallSample' and controlled==1)
    events[seat]=status
end
BMOutfit={
    validate=function(o) return o end,
    replay=function(p,preset,data,valid)
        assert(p~=1 and p==controlled and valid() and actors[p]==tonumber(preset.model))
        seen[p]=data.outfit
        return data.outfit
    end,
    checkSpawn=function(p,_,data,valid) return valid() and seen[p]==data.outfit end
}
for id,r in pairs(warm.extras) do r.look.outfit={refs='base'..id} end
assert(warm.dressWall(1) and controlled==1 and transfers==8)
for id,r in pairs(warm.extras) do
    assert(seen[r.ped].refs=='base'..id and r.dressed and events[r.index]=='matched')
end
assert(warm.dressWall(1) and transfers==8)
local function atSeat(id)
    if id==1 then return warm.owner.site end
    for _,r in pairs(warm.extras) do if r.ped==id then return r.site end end
end
GetEntityCoords=atSeat
actors[1]=tonumber(BMConfig.presets[3].model)
assert(not warm.wallProblem(request,BMConfig.presets[3]))
request.outfit={}
assert(warm.wallProblem(request,BMConfig.presets[3])=='outfit')
request.loadedAppearance={}
GetEntityCoords=function(id) if id==1 then return {x=0,y=0,z=0} end return atSeat(id) end
assert(warm.wallProblem(request,BMConfig.presets[3])=='absent')
GetEntityCoords=atSeat
warm.visibilityWarning=function(p) return p==warm.extras['2'].ped end
assert(warm.wallProblem(request,BMConfig.presets[3])=='absent')
warm.visibilityWarning=noop
local bad=warm.extras['2']
local partial=bad.ped
bad.dressed=nil
BMOutfit.replay=function() error('stream failed') end
assert(warm.dressWall(1) and controlled==1 and bad.failed and events[2]=='exception')
assert(not actors[partial] and bad.ped~=partial and lean[bad.ped])
Citizen.InvokeNative=noop
assert(warm.dressWall(1) and controlled==1 and events[2]=='transfer')
warm.clearWall()
actors[1]=nil
assert(not next(actors))
print('Five wall seats, independent lean poses, pan endpoint and cleanup passed')
