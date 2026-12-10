-- Shared kinematic action and observation contract. No engine dependencies.
local M={}
local pi=math.pi
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<=30000 end
local function vector(p) return type(p)=="table" and finite(p.x) and finite(p.y) and finite(p.z) end
function M.wrap(a) return (a+pi)%(2*pi)-pi end
local function atan2(y,x)
 if x>0 then return math.atan(y/x) end
 if x<0 then return math.atan(y/x)+(y>=0 and pi or -pi) end
 if y>0 then return pi/2 elseif y<0 then return -pi/2 end
 return 0
end
function M.advance(p,yaw,action)
 if not vector(p) or not finite(yaw) or math.abs(yaw)>2*pi then return nil,"invalid_pose" end
 local q={x=p.x,y=p.y,z=p.z}
 if action=="forward" or action=="back" then
  local d=action=="forward" and .5 or -.5
  q.x=q.x-math.sin(yaw)*d;q.z=q.z+math.cos(yaw)*d
 elseif action=="left" or action=="right" then yaw=yaw+(action=="left" and -.15 or .15)
 else return nil,"unknown_action" end
 return q,yaw -- intentionally unwrapped until interpolation has completed
end
function M.observe(p,yaw,goal)
 if not vector(p) or not vector(goal) or not finite(yaw) then return nil,"invalid_observation" end
 local dx,dz=goal.x-p.x,goal.z-p.z
 return {version=1,distance=math.sqrt(dx*dx+dz*dz),bearing=M.wrap(atan2(-dx,dz)-yaw)}
end
function M.choose(o)
 if type(o)~="table" or o.version~=1 or not finite(o.distance) or o.distance<0 or not finite(o.bearing) or math.abs(o.bearing)>pi then return nil,"invalid_observation" end
 if o.distance<=.4 then return "stop" end
 if o.bearing>.12 then return "right" elseif o.bearing<-.12 then return "left" end
 return "forward"
end
function M.keys(c)
 if type(c)~="table" or not c.aux1 then return nil end
 -- Deliberately one action at a time, reject contradictory directions.
 if c.left and c.right or c.up and c.down then return nil end
 if c.left then return "left" elseif c.right then return "right" elseif c.up then return "forward" elseif c.down then return "back" end
end
local goals={{x=0,y=0,z=4},{x=4,y=0,z=0},{x=-4,y=0,z=0},{x=0,y=0,z=-4},{x=3,y=0,z=3},{x=-3,y=0,z=3},{x=3,y=0,z=-3},{x=-3,y=0,z=-3}}
local modes={accurate=true,mirrored=true,reversed=true,idle=true}
function M.trial(goal,mode)
 if not vector(goal) or not modes[mode] then return nil,"invalid_trial" end
 local p,yaw={x=0,y=0,z=0},0
 local steps=0;local reached=false
 for i=1,80 do
  local o=M.observe(p,yaw,goal)
  if o.distance<=.4 then reached=true;break end
  if mode=="mirrored" then o.bearing=-o.bearing end
  local action=mode=="idle" and "stop" or M.choose(o)
  if action=="stop" then break end
  if mode=="reversed" then
   if action=="left" then action="right" elseif action=="right" then action="left" end
  end
  p,yaw=M.advance(p,yaw,action);yaw=M.wrap(yaw);steps=steps+1
 end
 local distance=M.observe(p,yaw,goal).distance
 return {reached=reached or distance<=.4,steps=steps,remaining=distance}
end
function M.campaign()
 local out={}
 for _,mode in ipairs({"accurate","mirrored","reversed","idle"}) do
  local r={mode=mode,reached=0,trials=#goals,steps=0,remaining=0}
  for _,g in ipairs(goals) do
   local t=M.trial(g,mode)
   if t.reached then r.reached=r.reached+1 end
   r.steps=r.steps+t.steps;r.remaining=r.remaining+t.remaining
  end
  r.remaining=r.remaining/#goals;out[#out+1]=r
 end
 return out
end
function M.selftest()
 local p={x=0,y=0,z=0};local r={}
 local q,y=M.advance(p,0,"forward");r.forward=q.z==.5 and q.x==0 and y==0 and p.z==0
 q,y=M.advance(p,pi/2,"forward");r.oriented=math.abs(q.x+.5)<1e-9 and math.abs(q.z)<1e-9
 q,y=M.advance(p,0,"right");r.turn=y==.15 and q.x==0 and q.z==0
 r.unknown=not M.advance(p,0,"bad")
 r.deadman=M.keys({up=true})==nil and M.keys({aux1=true,up=true})=="forward"
 r.conflict=M.keys({aux1=true,up=true,down=true})==nil
 r.left=M.choose(M.observe(p,0,{x=1,y=0,z=0}))=="left"
 r.stop=M.choose(M.observe(p,0,p))=="stop"
 r.invalid=not M.choose({version=1,distance=1,bearing=9})
 local c=M.campaign();r.closed_loop=c[1].reached==8;r.controls=c[2].reached<c[1].reached and c[3].reached<c[1].reached and c[4].reached==0
 return r
end
return M
