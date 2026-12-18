-- GTA VI clothing categories (JOAAT of the kit slot names).
-- Both ends accept only these removal keys. No raw item/variant requests.
BMConfig.removable = {
    ['3F7F3587']='Badge',
    B82D0DBA='Jacket', E06D30CE='Coat', ['70D4BE6A']='Hoodie', ['690FFEE0']='Sweatshirt',
    ['485EE834']='Vest', AC641C9A='Gilet', ['1B3E549C']='Shirt', B7174333='T-shirt',
    ['3F50F104']='Tank top', ['1D4C528A']='Trousers', ['917311A8']='Shorts', A0E3AB7F='Skirt',
    D7C6BADD='Shoes', ['777EC6EF']='Boots', ['7B420F92']='Socks', ['9925C067']='Hat',
    ['119F1244']='Helmet', ['7505EF42']='Mask', ['7A4CDFC3']='Goggles', D49A5421='Sunglasses',
    AA762282='Glasses', BCC9A791='Headphones', ['284F1925']='Necklace', ['7FE84E9E']='Watch',
    E42FA6F7='Bracelet', ['7939AA29']='Ring', EABE0032='Gloves', A0D27180='Backpack',
    B8F8D0AE='Bandana', ['5FC29285']='Neckwear', ['76F0E272']='Apron', C612EE21='Anklet',
    ['30A19102']='Body chain', ['5438003C']='Hair accessory', ['1B2AE76C']='Piercing',
    ['2BBA24D3']='Belt buckle', E067789F='Dress', ['908852AF']='Bodysuit',
    ['1FA32872']='Swimsuit', AC82AD6B='Full outfit', ['596DBAB8']='Costume'
}
BMConfig.underwearSlots={A997270C='Bra',['768BC00A']='Underwear',B26E035D='Lingerie'}
if BMConfig.underwearRemovable then
    for code,label in pairs(BMConfig.underwearSlots) do BMConfig.removable[code]=label end
end
function BMConfig.lockedUnderwear(key)
    return not BMConfig.underwearRemovable and type(key)=='string' and key:sub(1,4)=='off:'
        and BMConfig.underwearSlots[key:sub(5)]~=nil
end
function BMConfig.removalSlot(key)
    if type(key)=='string' and key:sub(1,4)=='off:' and BMConfig.removable[key:sub(5)] then
        return tonumber(key:sub(5),16)
    end
end

-- Shared cosmetic allowlist for inventory-owned clothing.
function BMConfig.cosmeticChoices(source)
    local out={}
    if type(source)=='table' then
        for _,name in ipairs({'Hair','Hair colour','Facial hair','Beard colour','Brows','Chest hair','Makeup','Nails','Tattoos'}) do
            if source[name]~=nil then out[name]=source[name] end
        end
    end
    return out
end
