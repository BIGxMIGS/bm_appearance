-- Optional derived cache. The profile's validated wear, styles and hair remain authoritative.
BMOutfit={}
local F=BMOutfit
F.body={['378AD10C']=true,EA24B45E=true,['3817131D']=true,['44925BFD']=true}
-- Stable native identity channels. Only the four core parts are required.
-- Hair, brows, makeup, tattoos and morph controls remain independently editable.
F.identitySlots={['2B7F9BC8']=true,['83A664E7']=true,['96EDAE5C']=true,
    BB5A1E47=true,F87BA513=true}
for c in pairs(F.body) do F.identitySlots[c]=true end
function F.enabled()
    return (BMConfig.fastLoad==true or BMConfig.fastLoad=='capture') and BMConfig.clothingAfterEntry=='creator'
end
local function hex(v)
    return type(v)=='string' and #v==8 and v:match('^[0-9A-F]+$')
end
local function only(t,a,b,c)
    for k in pairs(t) do if k~=a and k~=b and k~=c then return false end end
    return true
end
function F.validate(o,model,wear,styles)
    if type(o)~='table' or o.v~=2 or type(model)~='string' or o.model~=model or #model>18
        or not only(o,'v','model','items') or type(o.items)~='table' then return end
    local n=#o.items
    if n<4 or n>64 then return end
    for k in pairs(o.items) do
        if type(k)~='number' or not math.tointeger(k) or k<1 or k>n then return end
    end
    local seen,byId={},{}
    for i=1,n do
        local p=o.items[i]
        if type(p)~='table' or not only(p,'h','v','c') or not hex(p.h) or not hex(p.v) or not hex(p.c)
            or p.h=='00000000' or p.c=='00000000' or seen[p.c] or byId[p.h] then return end
        seen[p.c],byId[p.h]=p,p
        local v=(styles or {})['s'..p.c..p.h]
        if v and p.v~=v and not ((v=='00000000' or v=='44E21C90') and (p.v=='00000000' or p.v=='44E21C90')) then return end
    end
    for c in pairs(F.body) do if not seen[c] then return end end
    for key,id in pairs(wear or {}) do
        if id=='off' then
            if seen[key:sub(5)] then return end
        elseif not byId[id] then
            -- Ink may be visible only in the component reader. Keep its editor
            -- intent separate without letting it veto a complete clothing read.
            if key~='ink:'..id or not (BMConfig.clothing or {})[id] then return end
        elseif F.identitySlots[byId[id].c] then return end
    end
    -- Closed fields and fixed-width strings bound the encoded snapshot to < 4 KiB.
    return o
end
-- A bag swap can update the profile without going through the creator.
function F.intent(profile)
    local parts={}
    for _,field in ipairs({'wear','styles','hair'}) do
        for k,v in pairs(profile[field] or {}) do parts[#parts+1]=field..':'..k..'='..v end
    end
    table.sort(parts)
    return table.concat(parts,'|')
end
-- Fast loading cannot add a private grant. A model can already wear its own
-- recorded defaults, otherwise a private piece must match validated intent.
local function checked(o,preset,row)
    if not F.validate(o,preset.model,row.wear,row.styles) then return end
    local model=('%016X'):format(tonumber(preset.model))
    for _,p in ipairs(o.items) do
        local item=(BMConfig.npcPieces or {})[p.h]
        if item then
            local v=p.v=='00000000' and item.variants['44E21C90'] and '44E21C90' or p.v
            if item.category~=p.c or not item.variants[v] then return end
            if (row.wear or {})[item.slot]~=p.h and not (item.sources[model] or {})[v] then return end
        end
        if F.identitySlots[p.c] and (BMConfig.clothing or {})[p.h]~=nil then return end
    end
    for name,slot in pairs({Hair='864B03AE',['Hair colour']='83BC550A'}) do
        local expected=(row.hair or {})[name]
        if expected then
            local found=false
            for _,p in ipairs(o.items) do
                if p.c==slot and p.h==expected:sub(1,8) then found=true end
            end
            if not found then return end
        end
    end
    return o
end
-- Identity is server-owned. The network snapshot remains a derived v2 cache.
-- Own copies of the hashes ensure that modifying a cached item cannot mutate it.
local function validIdentity(id,model)
    if type(id)~='table' or id.v~=1 or id.model~=model or type(id.parts)~='table' then return end
    local seen={}
    for c,value in pairs(id.parts) do
        if not F.identitySlots[c] or type(value)~='string' or #value~=16 then return end
        local h=value:sub(1,8)
        if not hex(h) or h=='00000000' or not hex(value:sub(9)) or seen[h]
            or (BMConfig.clothing or {})[h]~=nil or (BMConfig.npcPieces or {})[h] then return end
        seen[h]=true
    end
    for c in pairs(F.body) do if not id.parts[c] then return end end
    return id
end
local function extract(o)
    local id={v=1,model=o.model,parts={}}
    for _,p in ipairs(o.items) do
        if F.identitySlots[p.c] then id.parts[p.c]=p.h..p.v end
    end
    return validIdentity(id,o.model)
end
function F.identity(profile,preset,legacy)
    if not F.enabled() or not preset then return end
    local saved=validIdentity(profile.identity,preset.model)
    if saved then return saved end
    -- Import only complete, validated snapshots from the same character.
    local old=checked(profile.outfit,preset,profile)
    if old then return extract(old) end
    -- Only import styles from a previously persisted profile, never a new
    -- clothing request. Duplicate or incomplete core slots are inconclusive.
    if legacy and type(profile.styles)=='table' and (profile.bm_ped or profile.jdm_ped)==preset.id and preset.id then
        local id={v=1,model=preset.model,parts={}}
        for k,v in pairs(profile.styles) do
            if type(k)=='string' and #k==17 and k:match('^s%x+$') then
                local c=k:sub(2,9)
                if F.identitySlots[c] then
                    if id.parts[c] or not hex(v) then return end
                    id.parts[c]=k:sub(10)..v
                end
            end
        end
        return validIdentity(id,preset.model)
    end
end
local function matchesIdentity(id,o)
    local actual=extract(o)
    if not actual then return false end
    for c,value in pairs(id.parts) do
        local got=actual.parts[c]
        if not got or got:gsub('44E21C90$','00000000')~=value:gsub('44E21C90$','00000000') then return false end
    end
    return true
end
function F.identityStyles(styles,id)
    if not id then return styles end
    local out={}
    for k,v in pairs(styles or {}) do
        if not id.parts[k:sub(2,9)] then out[k]=v end
    end
    for c,value in pairs(id.parts) do out['s'..c..value:sub(1,8)]=value:sub(9) end
    return out
end
-- Old saves can still be read without skin. New snapshots must include it.
function F.hasSkin(o)
    for _,p in ipairs(o and o.items or {}) do
        if p.c=='2B7F9BC8' then return true end
    end
    return false
end
-- A legacy snapshot can predate the skin slot. Only import a single
-- unambiguous value from this character's persisted styles.
local function savedSkin(profile,preset)
    if not profile or (profile.bm_ped or profile.jdm_ped)~=preset.id then return end
    local found
    for key,v in pairs(profile.styles or {}) do
        if type(key)=='string' and #key==17 and key:sub(1,9)=='s2B7F9BC8' then
            if found or not hex(key:sub(10)) or not hex(v) then return end
            found={c='2B7F9BC8',h=key:sub(10),v=v}
        end
    end
    return found
end
function F.save(profile,o,preset,previous)
    if F.enabled() and BMConfig.fastLoad==true then
        local candidate=checked(o,preset,profile)
        if not F.hasSkin(candidate) then return false end
        local old=F.identity(previous or {},preset,true)
        local skin=not (old and old.parts['2B7F9BC8']) and savedSkin(previous,preset)
        if skin and not matchesIdentity({parts={[skin.c]=skin.h..skin.v}},candidate) then return false end
    end
    return F.store(profile,o,preset,previous)
end
function F.store(profile,o,preset,previous)
    local id=F.identity(previous or profile,preset,previous~=nil)
    local candidate=F.enabled() and preset and checked(o,preset,profile) or nil
    if id and o and (not F.validate(o,preset.model) or not matchesIdentity(id,o)) then
        return false
    end
    if candidate and id then
        local complete=extract(candidate)
        for c,value in pairs(id.parts) do complete.parts[c]=value end
        id=complete
    end
    profile.identity=id or (candidate and extract(candidate)) or nil
    profile.styles=F.identityStyles(profile.styles,profile.identity)
    profile.outfit=candidate
    profile.outfitIntent=candidate and F.intent(profile) or nil
    return true
end
function F.load(profile,preset,row)
    if not F.enabled() or not preset then return end
    local id=F.identity(profile,preset,true)
    row.styles=F.identityStyles(row.styles,id)
    if not profile.outfit or profile.outfitIntent~=F.intent(row) then return end
    local o=checked(profile.outfit,preset,row)
    if o and not F.hasSkin(o) then
        local skin=savedSkin(profile,preset)
        if skin then
            local items={table.unpack(o.items)}
            items[#items+1]=skin
            o=checked({v=2,model=o.model,items=items},preset,row)
        end
    end
    if o and (not id or matchesIdentity(id,o)) then return o end
end
