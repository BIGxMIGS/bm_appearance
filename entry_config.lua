JDMEntry = {
    -- 'external' hands garments and accessories to an inventory after entry.
    clothingAfterEntry = 'creator',
    faceLab = true, -- Local control inspector for the custom test client.
    -- Optional older single-slot method. It can rebuild the outfit and lose body parts.
    allowLegacyReplacement = true,
    switchKey = "F7",
    -- Reserve 1800000 and above for private character sessions.
    bucketBase = 1800000,
    -- Manual HOME capture. Keep the original ped height and native heading.
    room = {label="JDM studio", interior=true, fixed=true, x=1.373, y=3514.733, z=3.717, heading=2.69},
    studio = {x = -2283.9, y = -5936.5, z = 2.9, heading = 90.0},
    presets = {
        -- GTA VI 64-bit model keys from the public gta6-native-db model table.
        {id = 'woman-casual', label = 'Casual', group = 'Women', model = '0xF6D07DE836D2458B'},
        {id = 'woman-weekend', label = 'Weekend', group = 'Women', model = '0x97B7F23250C42101'},
        {id = 'woman-evening', label = 'Evening', group = 'Women', model = '0xD4CB29AF7A2C9401'},
        {id = 'man-casual', label = 'Casual', group = 'Men', model = '0x7A6604249727B63F'},
        {id = 'man-weekend', label = 'Weekend', group = 'Men', model = '0x57703B892E19BFB7'},
        {id = 'man-evening', label = 'Evening', group = 'Men', model = '0x91D8F38C82134E06'}
    },
    spawns = {
        {id = 'keys', label = 'The Keys', detail = 'South coast', x = -2283.9, y = -5936.5, z = 2.9, heading = 90.0},
        {id = 'ocean', label = 'Ocean Beach', detail = 'Vice Beach', x = 1628.0, y = 130.2, heading = 90.0},
        {id = 'stockyard', label = 'Stockyard', detail = 'Vice City', x = -356.4, y = 1839.0, heading = 180.0}
    }
}

function JDMEntry.find(list, id)
    for _, item in ipairs(list) do
        if item.id == id then return item end
    end
end

local styles = {
    {'sport', 'Sport', '71458D0B04B43BE6', '4554DD7544D4916D'},
    {'street', 'Street', 'F019A3A9EAB9C7A6', 'CB497456903293DE'},
    {'trail', 'Trail', 'DD02DB0F61E4BB6F', 'B50ECC15B661FDE5'},
    {'yoga', 'Yoga', '201823EAD37CAABA', '91E16AFB10DB2C21'},
    {'club', 'Golf club', '8F1DD017599745F8', '84A9F662ACAE3344'},
    {'local', 'City', '359C45C3DC9C9E9C', '6F4A92E77592F563'}
}
for _, style in ipairs(styles) do
    for index, group in ipairs({'Women','Men'}) do
        local prefix = index == 1 and 'woman-' or 'man-'
        table.insert(JDMEntry.presets, {id=prefix..style[1], label=style[2], group=group, model='0x'..style[index+2]})
    end
end


