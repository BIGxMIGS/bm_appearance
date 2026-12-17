-- Optional preferred preset IDs for the first card in each tab.
local first = {Women = '', Men = ''}
local rows = assert(json.decode(assert(LoadResourceFile(GetCurrentResourceName(), 'npc_models.json'))))
local seen = {}
for _, preset in ipairs(JDMEntry.presets) do seen[preset.model] = true end
for _, preset in ipairs(rows) do
    if not seen[preset.model] then
        table.insert(JDMEntry.presets, preset)
        seen[preset.model] = true
    end
end
for index, preset in ipairs(JDMEntry.presets) do
    if first[preset.group] == preset.id then
        table.remove(JDMEntry.presets, index)
        table.insert(JDMEntry.presets, 1, preset)
    end
end
