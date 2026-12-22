assert(math.type(BMConfig.maxCharacters)=='integer' and BMConfig.maxCharacters>=1 and BMConfig.maxCharacters<=32,'maxCharacters must be 1 to 32')
function BMConfig.find(list,id)
    for _,item in ipairs(list) do if item.id==id then return item end end
end
function BMConfig.loadWardrobe()
    local enabled={}
    local rows=json.decode(assert(LoadResourceFile(GetCurrentResourceName(),'shared/wardrobe.json')))
    for _,item in ipairs(rows) do
        if item.group=='Tattoos' then item.slot='ink:'..item.id end
        if BMConfig.clothing[item.id] then enabled[#enabled+1]=item end
    end
    return enabled
end
local first=BMConfig.firstPreset
local rows = assert(json.decode(assert(LoadResourceFile(GetCurrentResourceName(), 'shared/npc_models.json'))))
local seen = {}
-- Recognise legacy IDs even when upgrading with an older config.lua.
local legacy = {}
for _, style in ipairs({'casual','weekend','evening','sport','street','trail','yoga','club','local','golf','city'}) do
    legacy['man-'..style],legacy['woman-'..style] = true,true
end
for _, preset in ipairs(BMConfig.presets) do
    if legacy[preset.id] then preset.savedOnly = true end
    seen[preset.model] = true
end
for _, preset in ipairs(rows) do
    if BMConfig.peds[preset.id] and not seen[preset.model] then
        table.insert(BMConfig.presets, preset)
        seen[preset.model] = true
    end
end
for index, preset in ipairs(BMConfig.presets) do
    if first[preset.group] == preset.id then
        table.remove(BMConfig.presets, index)
        table.insert(BMConfig.presets, 1, preset)
    end
end

assert(#BMConfig.presets>0,'Enable at least one ped in config.lua')
