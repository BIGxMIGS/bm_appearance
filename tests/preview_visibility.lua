-- Simulate selector transitions without loading game assets.
local f=assert(io.open('client/main.lua'))
local source=f:read('a')
f:close()
local code=assert(source:match('(function warm.mask.-)function warm.clear'))
local warm={}
assert(load('local warm=... '..code))(warm)
local models={[1]=10,[2]=20,[3]=30,[4]=40}
local alpha={[1]=255,[2]=145,[3]=0,[4]=255}
function DoesEntityExist(p)return models[p]~=nil end
function GetEntityModel(p)return models[p]end
function GetEntityAlpha(p)return alpha[p]end
function SetEntityAlpha(p,a)alpha[p]=a end
function ResetEntityAlpha(p)alpha[p]=255 end
for _,p in ipairs({1,1,2,3,4,2}) do warm.mask(p) assert(alpha[p]==0) end
models[4]=41
warm.reveal()
assert(alpha[1]==255 and alpha[2]==145 and alpha[3]==0 and alpha[4]==0)
warm.mask(1)
warm.mask(2)
models[1]=nil
alpha[2]=197
warm.reveal()
assert(alpha[1]==0 and alpha[2]==197)
local hidden
function SetEntityLocallyInvisible(p)hidden=p end
warm.mask(2)
warm.reveal()
assert(hidden==2 and alpha[2]==197 and not warm.masked)
assert(warm.visibilityWarning(1):find('missing'))
assert(warm.visibilityWarning(3):find('transparent'))
function IsEntityVisible()return false end
assert(warm.visibilityWarning(2):find('hidden'))
function IsEntityVisible()return true end
assert(not warm.visibilityWarning(2))
local current=3
function PlayerPedId()return current end
local function active()return true end
function Wait()end
warm.loadingRoster=true
warm.recoverPreview(3,30,active)
assert(alpha[3]==0)
warm.loadingRoster=nil
warm.recoverPreview(3,31,active)
warm.recoverPreview(3,30,function()return false end)
assert(alpha[3]==0)
warm.recoverPreview(3,30,active)
assert(alpha[3]==255 and alpha[4]==0)
alpha[3]=0
function ResetEntityAlpha()end
function Wait()current=2 end
warm.recoverPreview(3,30,active)
assert(alpha[3]==0 and alpha[2]==197)
function Wait()end
warm.recoverPreview(2,20,active)
assert(alpha[2]==197)
current=3
warm.recoverPreview(3,30,active)
assert(alpha[3]==255 and alpha[4]==0)
print('Preview visibility passed')
