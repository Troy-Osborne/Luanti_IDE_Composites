-- Bounded local survey missions. The world retains actuation authority.
return function(drive)
 local M={}
 local function copy(t) local c={} for k,v in pairs(t) do c[k]=type(v)=="table" and copy(v) or v end return c end
 local function integer(n) return type(n)=="number" and n>=0 and n<=1e9 and n%1==0 end
 local function valid(o) return type(o)=="table" and type(o.machine)=="string" and integer(o.revision) and drive.observe(o.position,o.yaw,o.position)~=nil end
 function M.new(id,o,goal)
  if type(id)~="string" or not valid(o) then return nil,"invalid_start" end
  local v=drive.observe(o.position,o.yaw,goal)
  if not v or v.distance>3 or v.distance<.5 or goal.y~=o.position.y then return nil,"invalid_goal" end
  return {id=id,body=o.machine,goal=copy(goal),revision=o.revision,steps=0,status="assigned",last=copy(o),controller="local-reference"}
 end
 function M.propose(t,o)
  if t.status~="assigned" then return nil,"not_active" end
  if not valid(o) or o.machine~=t.body or o.revision~=t.revision then return nil,"stale_or_missing_body" end
  local v=drive.observe(o.position,o.yaw,t.goal)
  if not v then return nil,"invalid_observation" end
  if v.distance<=.4 then return "stop" end
  if t.steps>=24 then return nil,"action_budget" end
  return drive.choose(v)
 end
 function M.confirm(t,before,after,action)
  if M.propose(t,before)~=action or (action~="forward" and action~="left" and action~="right") or not valid(after) or after.machine~=t.body or after.revision~=t.revision+1 then return nil,"unconfirmed_action" end
  local p,y=drive.advance(before.position,before.yaw,action)
  if not p or math.abs(p.x-after.position.x)+math.abs(p.y-after.position.y)+math.abs(p.z-after.position.z)>1e-5 or math.abs(drive.wrap(y-after.yaw))>1e-5 then return nil,"unexpected_pose" end
  local q=copy(t);q.revision=after.revision;q.steps=q.steps+1;q.last=copy(after);return q
 end
 function M.finish(t,status,reason)
  local q=copy(t);q.status=status;q.reason=reason;return q
 end
 function M.selftest()
  local o={machine="m1",revision=0,position={x=0,y=0,z=0},yaw=0}
  local t=M.new("survey",o,{x=0,y=0,z=2});local r={}
  r.start=t and t.status=="assigned";r.action=M.propose(t,o)=="forward"
  local a=copy(o);a.position.z=.5;a.revision=1
  local q=M.confirm(t,o,a,"forward");r.confirm=q and q.steps==1 and q.revision==1 and t.steps==0
  r.stale=not M.propose(q,o);r.duplicate=not M.confirm(q,o,a,"forward")
  local b=copy(a);b.position.z=1.7;r.wrong_pose=not M.confirm(t,o,b,"forward")
  r.goal=not M.new("survey",o,{x=0,y=0,z=9})
  local done=copy(q);done.last.position.z=2;r.arrival=M.propose(done,done.last)=="stop"
  local cap=copy(q);cap.steps=24;r.budget=not M.propose(cap,a)
  r.finished=not M.propose(M.finish(q,"cancelled","operator"),a)
  return r
 end
 return M
end
