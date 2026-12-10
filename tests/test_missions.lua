local root="games/luanti_ide_lab/mods/lab_machines/"
local d=dofile(root.."drive.lua")
local m=dofile(root.."mission.lua")(d)
local n=0
for k,v in pairs(m.selftest()) do assert(v==true,k);n=n+1 end
print(n.." mission checks passed")
for _,yaw in ipairs({0,math.pi/2,-math.pi/2,math.pi}) do
 local p={x=0,y=0,z=0};local o={machine="m1",revision=0,position=p,yaw=yaw}
 local t=assert(m.new("test",o,{x=-2*math.sin(yaw),y=0,z=2*math.cos(yaw)}))
 for i=1,24 do
  local a=assert(m.propose(t,o));if a=="stop" then break end
  local q,y=d.advance(o.position,o.yaw,a)
  local after={machine="m1",revision=o.revision+1,position=q,yaw=d.wrap(y)}
  t=assert(m.confirm(t,o,after,a));o=after
 end
 assert(m.propose(t,o)=="stop" and t.steps==4)
end
print("4/4 orientation trials passed")
