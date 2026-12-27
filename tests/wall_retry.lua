local file=assert(io.open('client/main.lua'))
local src=file:read('a')
file:close()
local retry=assert(src:match('(local function current%(%)%s+return opened and inEntry and staging and generation==epoch and warm.rosterView.-)if ran and success and action=='))
local function test(mode)
    local tries,closes,delay=0,0,0
    local env=setmetatable({
        opened=true,inEntry=true,staging=true,generation=2,epoch=2,
        warm={rosterView=mode~='editor'},data={wallKey='current'},
        BMConfig={selector={}},BMOutfit={},preset={model='1'},
        PlayerPedId=function()return 1 end,ClearFocus=function()end,
        TriggerServerEvent=function()end,
        clearCamera=function() closes=closes+1 end,
    },{__index=_G})
    env.Wait=function(ms)
        delay=delay+ms
        if mode=='cancel' and ms==1250 then env.generation=3 end
    end
    env.warm.reveal=function() env.warm.loadingRoster=nil end
    env.warm.recoverPreview=function() end
    env.warm.wallProblem=function()
        if tries==1 or mode=='missing' then return 'absent' end
    end
    env.prepare=function()
        tries=tries+1
        if mode=='editor' or mode=='failed' and tries==1 then return false end
        env.warm.loadingRoster=mode~='pan'
        return true
    end
    local success=assert(load(retry..' return success','retry','t',env))()
    assert(closes<=1 and tries<=2)
    return success,tries,delay
end
local ok,n,ms=test('recover')
assert(ok and n==2 and ms==2350)
ok,n=test('failed') assert(ok and n==2)
ok,n=test('missing') assert(not ok and n==2)
ok,n=test('cancel') assert(not ok and n==1)
ok,n=test('editor') assert(not ok and n==1)
ok,n,ms=test('pan') assert(ok and n==1 and ms==0)
print('Selector retry, cancellation, editor isolation and pan passed')
