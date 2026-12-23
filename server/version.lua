-- Only read public release metadata. Never download or execute release assets.
local releases = 'https://github.com/BIGxMIGS/bm_appearance/releases'
local endpoint = 'https://api.github.com/repos/BIGxMIGS/bm_appearance/releases/latest'

local function report(colour, message)
    print(('\27[1;%dm[BM Appearance] %s\27[0m %s'):format(colour, message, releases))
end

local function parse(tag)
    if type(tag) ~= 'string' then return end
    local a,b,c = tag:match('^[vV]?(%d+)%.(%d+)%.(%d+)$')
    if not a or #a > 9 or #b > 9 or #c > 9 then return end
    return {tonumber(a), tonumber(b), tonumber(c)}
end

local function check()
    local installed = GetResourceMetadata(GetCurrentResourceName(), 'version', 0)
    local current = parse(installed)
    if not current then return report(93, 'CHECK UNAVAILABLE | Invalid local version.') end
    if type(PerformHttpRequest) ~= 'function' then
        return report(93, 'CHECK UNAVAILABLE | HTTP support missing.')
    end
    PerformHttpRequest(endpoint, function(status, body)
        if status ~= 200 then
            return report(93, 'CHECK UNAVAILABLE | GitHub HTTP ' .. tostring(status))
        end
        local ok, data = pcall(json.decode, body)
        local latest = ok and type(data) == 'table' and parse(data.tag_name)
        if not latest or data.draft or data.prerelease then
            return report(93, 'CHECK UNAVAILABLE | Unexpected release data.')
        end
        local localVersion, remoteVersion = table.concat(current, '.'), table.concat(latest, '.')
        for i = 1, 3 do
            if latest[i] > current[i] then
                return report(91, 'UPDATE AVAILABLE | Installed v' .. localVersion .. ' | Latest v' .. remoteVersion)
            elseif latest[i] < current[i] then
                return report(92, 'AHEAD OF RELEASE | Installed v' .. localVersion .. ' | Latest v' .. remoteVersion)
            end
        end
        report(92, 'UP TO DATE | v' .. localVersion)
    end, 'GET', '', {['User-Agent']='BM-Appearance', Accept='application/vnd.github+json'})
end

CreateThread(function()
    while true do
        local ok = pcall(check)
        if not ok then report(93, 'CHECK UNAVAILABLE | Could not start the version check.') end
        Wait(24 * 60 * 60 * 1000)
    end
end)
