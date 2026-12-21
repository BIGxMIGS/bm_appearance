BMStores={}
local cfg=BMConfig.retail
local function load(name)
    return json.decode(assert(LoadResourceFile(GetCurrentResourceName(),'shared/'..name..'.json')))
end
local data=load('retail')
BMStores.data=data
BMStores.reviews=load('compatibility')
BMStores.sites=load('branches')
-- A local config overrides the packaged survey. The server applies saved edits last.
for id,point in pairs(load('desks')) do
    if cfg.desks[id]==nil then cfg.desks[id]=point end
end
for id,zone in pairs(cfg.tattooZones) do data.zones[id]=zone end
function BMStores.price(id)
    local n=data.prices[id]
    if n and n>0 and cfg.markupPercent>=0 then return math.floor(n*(100+cfg.markupPercent)/100+0.5) end
end
function BMStores.nearest(v)
    if not v then return end
    local best,site,point,room=math.huge
    local function consider(s,p,fitting)
        if not p then return end
        local d=(v.x-p.x)^2+(v.y-p.y)^2+(v.z-p.z)^2
        local radius=p.radius or (p==s and cfg.radius or cfg.deskRadius)
        if d<best and d<=radius^2 and math.abs(v.z-p.z)<3 then
            best,site,point,room=d,s,p,fitting
        end
    end
    for _,s in ipairs(BMStores.sites) do
        consider(s,cfg.desks[s.id] or s,false)
        consider(s,cfg.rooms[s.id],true)
    end
    return site,point,room
end
function BMStores.compatible(wear)
    local ids={}
    for _,v in pairs(wear) do ids[v]=true end
    for _,pair in ipairs(cfg.conflicts) do
        if ids[pair[1]] and ids[pair[2]] then return false end
    end
    return true
end
