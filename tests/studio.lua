local f=assert(io.open('client/main.lua'))
local code=f:read('a')
f:close()
warm,anchor,viewForward,camera,opened,BMConfig={},{x=1,y=2,z=3},{x=0,y=1},1,true,{studioFill=1}
function vector3(x,y,z) return {x=x,y=y,z=z} end
local frames=0
function DrawLightWithRange(pos,r,g,b,range,strength)
    assert(pos.x==.75 and pos.y==3.45 and pos.z==3.63)
    assert(range==4.5 and strength==1.65)
    frames=frames+1
end
assert(load(assert(code:match('(function warm.studioLight%(%).-\nend)'))))()
for i=1,240 do
    staging=i%3==0
    warm.studioLight()
end
assert(frames==240)
warm.rosterView=true
warm.studioLight()
warm.rosterView=false
warm.flying=true
warm.studioLight()
warm.flying=false
BMConfig.studioFill=0
warm.studioLight()
assert(frames==240)
print('Studio lamp fixed for 240 ticks including loading, off during wall and flight')
