-- Version 4 runtime, compatible with existing version 2 appearance documents.
local A={body={},identitySlots={}}
BMOutfit=A
for _,id in ipairs({'378AD10C','EA24B45E','3817131D','44925BFD'}) do
    A.body[id],A.identitySlots[id]=true,true
end
for _,id in ipairs({'2B7F9BC8','83A664E7','96EDAE5C','BB5A1E47','F87BA513'}) do A.identitySlots[id]=true end
function A.enabled()
    return BMConfig.clothingAfterEntry=='creator' and (BMConfig.fastLoad==true or BMConfig.fastLoad=='capture')
end
local function word(x)
    return type(x)=='string' and #x==8 and x:find('^[0-9A-F]+$')~=nil
end
local function valid(x) return word(x) and x~='00000000' end
local function style(x) return x=='44E21C90' and '00000000' or x end
local function keys(t,schema)
    if type(t)~='table' then return false end
    for k in pairs(t) do if not schema[k] then return false end end
    return true
end
-- VI:MP v1 asset reference header followed by 1..6 packed 12-byte references.
function A.validRefs(t,m)
    if type(t)~='string' or #t>189 or type(m)~='string' then return false end
    local key,packed=t:match('^v1:6af783d4:(%x+):(%x+)$')
    if not key or #key~=16 or key~=m:lower():gsub('^0x','') or packed:sub(1,2)~='01' then return false end
    local n=tonumber(packed:sub(3,4),16)
    return n and n>=1 and n<=6 and #packed==16+24*n and packed:sub(5,8)=='0000'
end
local header={v=true,items=true,model=true,refs=true}
local fields={h=true,c=true,v=true,rendered=true}
local function index(o,model,wear,styles)
    if not keys(o,header) or type(model)~='string' or #model>18 or model~=o.model
        or (o.refs~=nil and not A.validRefs(o.refs,model)) or o.v~=2 or type(o.items)~='table' then return end
    local count=#o.items
    if count<4 or count>64 then return end
    local byHash,bySlot={},{}
    for i in pairs(o.items) do
        if type(i)~='number' or i%1~=0 or i<1 or i>count then return end
    end
    for i=1,count do
        local r=o.items[i]
        if not keys(r,fields) or (r.rendered~=nil and r.rendered~=true) or not valid(r.c) or not valid(r.h) or not word(r.v)
            or byHash[r.h] or bySlot[r.c] then return end
        local expected=styles and styles['s'..r.c..r.h]
        if expected and style(expected)~=style(r.v) then return end
        byHash[r.h],bySlot[r.c]=r.c,r
    end
    for c in pairs(A.body) do if not bySlot[c] then return end end
    for name,id in pairs(wear or {}) do
        if type(name)~='string' or type(id)~='string' then return end
        if id=='off' then
            if bySlot[name:sub(5)] then return end
        elseif not byHash[id] then
            if name~='ink:'..id or not (BMConfig.clothing or {})[id] then return end
        elseif A.identitySlots[byHash[id]] then return end
    end
    return bySlot
end
function A.validate(o,model,wear,styles)
    if index(o,model,wear,styles) then return o end
end
function A.intent(data)
    local terms={}
    for _,name in ipairs({'styles','hair','wear'}) do
        for k,v in pairs(data[name] or {}) do terms[#terms+1]=name..':'..k..'='..v end
    end
    table.sort(terms)
    return table.concat(terms,'|')
end
local function identity(model,values)
    if type(values)~='table' then return end
    local locked,unique={},{}
    for c,value in pairs(values) do
        if not A.identitySlots[c] or type(value)~='string' or #value~=16 then return end
        local id=value:sub(1,8)
        if not valid(id) or not word(value:sub(9)) or unique[id] or
            (BMConfig.clothing or {})[id]~=nil or (BMConfig.npcPieces or {})[id] then return end
        unique[id],locked[c]=true,value
    end
    for c in pairs(A.body) do if not locked[c] then return end end
    return {v=1,parts=locked,model=model}
end
local function derive(o,preset,data)
    local rows=index(o,preset.model,data.wear,data.styles)
    if not rows then return end
    local values={}
    for c,r in pairs(rows) do
        if A.identitySlots[c] then values[c]=r.h..r.v end
        local def=(BMConfig.npcPieces or {})[r.h]
        if def then
            local v=def.variants[r.v] and r.v or (r.v=='00000000' and '44E21C90')
            local model=('%016X'):format(tonumber(preset.model))
            if def.category~=c or not def.variants[v] or
                ((data.wear or {})[def.slot]~=r.h and not (def.sources[model] or {})[v]) then return end
        end
    end
    for name,c in pairs({Hair='864B03AE',['Hair colour']='83BC550A'}) do
        local value=(data.hair or {})[name]
        if value and (not rows[c] or rows[c].h~=value:sub(1,8)) then return end
    end
    return identity(preset.model,values)
end
local function legacyParts(data,preset)
    local values={}
    if not preset.id or (data.bm_ped or data.jdm_ped)~=preset.id then return values end
    for k,v in pairs(data.styles or {}) do
        if type(k)=='string' and #k==17 and k:sub(1,1)=='s' then
            local c=k:sub(2,9)
            if A.identitySlots[c] then
                if values[c] or not word(v) or not valid(k:sub(10)) then return {} end
                values[c]=k:sub(10)..v
            end
        end
    end
    return values
end
function A.identity(data,preset,legacy)
    if not A.enabled() or not preset then return end
    local locked=data.identity
    local model=preset.model
    if type(locked)=='table' and locked.model==model and locked.v==1 then
        local id=identity(model,locked.parts)
        if id then return id end
    end
    local id=derive(data.outfit,preset,data)
    if id then return id end
    if legacy then return identity(model,legacyParts(data,preset)) end
end
function A.identityStyles(styles,id)
    if not id then return styles end
    local output={}
    for k,v in pairs(styles or {}) do if not id.parts[k:sub(2,9)] then output[k]=v end end
    for c,x in pairs(id.parts) do output['s'..c..x:sub(1,8)]=x:sub(9) end
    return output
end
local function consistent(prior,id)
    if not prior then return true end
    if not id then return false end
    for c,v in pairs(prior.parts) do
        local now=id.parts[c]
        if not now or v:sub(1,8)~=now:sub(1,8) or style(v:sub(9))~=style(now:sub(9)) then return false end
    end
    return true
end
function A.hasSkin(o)
    for _,r in ipairs(o and o.items or {}) do if r.c=='2B7F9BC8' then return true end end
    return false
end
local function persist(data,o,preset,previous,strict)
    local old=A.identity(previous or data,preset,previous~=nil)
    local id=A.enabled() and preset and derive(o,preset,data) or nil
    if strict and A.enabled() and BMConfig.fastLoad==true then
        if not id or not id.parts['2B7F9BC8'] then return false end
        local prior=previous and legacyParts(previous,preset)['2B7F9BC8']
        if prior and not (old and old.parts['2B7F9BC8']) and
            not consistent({parts={['2B7F9BC8']=prior}},id) then return false end
    end
    if o and not consistent(old,id) then return false end
    if id and old then for c,v in pairs(old.parts) do id.parts[c]=v end end
    data.identity=id or old
    data.styles=A.identityStyles(data.styles,data.identity)
    data.outfit=id and o or nil
    data.outfitIntent=id and A.intent(data) or nil
    return true
end
function A.save(data,o,preset,previous) return persist(data,o,preset,previous,true) end
function A.store(data,o,preset,previous) return persist(data,o,preset,previous,false) end
function A.load(data,preset,view)
    if not preset or not A.enabled() then return end
    local old=A.identity(data,preset,true)
    view.styles=A.identityStyles(view.styles,old)
    if not data.outfit or data.outfitIntent~=A.intent(view) then return end
    local o=data.outfit
    if not index(o,preset.model,view.wear,view.styles) then return end
    if not A.hasSkin(o) then
        local skin=legacyParts(data,preset)['2B7F9BC8']
        if skin then
            o={v=2,model=preset.model,items={table.unpack(o.items)}}
            o.items[#o.items+1]={c='2B7F9BC8',h=skin:sub(1,8),v=skin:sub(9)}
        end
    end
    local id=derive(o,preset,view)
    if id and consistent(old,id) then return o end
end

function A.contains(current,saved)
    if not saved then return true end
    local lookup=index(current,saved.model)
    if not lookup then return false end
    for _,p in ipairs(saved.items) do
        local actual=lookup[p.c]
        if not actual or actual.h~=p.h or style(actual.v)~=style(p.v) then return false end
    end
    return true
end
