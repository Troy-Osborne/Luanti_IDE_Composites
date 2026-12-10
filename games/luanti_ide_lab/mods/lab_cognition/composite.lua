-- Typed, inert, reusable component recipes. Trusted implementations only.
return function(memory,drive)
 local M={}
 local registry={
  bearing={role="sensor",input="observation",output="observation"},
  fixed={role="memory",input="observation",output="calibrated"},
  adaptive={role="memory",input="observation",output="calibrated"},
  seek={role="policy",input="calibrated",output="action"},
  idle={role="policy",input="calibrated",output="action"},
  discrete_drive={role="actuator",input="action",output="command"}
 }
 local roles={"sensor","memory","policy","actuator"}
 local function copy(v) if type(v)~="table" then return v end local c={} for k,x in pairs(v) do c[k]=copy(x) end return c end
 function M.catalog() return copy(registry) end
 function M.compile(recipe)
  if type(recipe)~="table" or #recipe~=4 then return nil,"four_components_required" end
  local n=0;for k in pairs(recipe) do if type(k)~="number" or k%1~=0 or k<1 or k>4 then return nil,"invalid_recipe" end;n=n+1 end
  if n~=4 then return nil,"invalid_recipe" end
  local input="observation";local plan={version=1,components={},links={}}
  for i,k in ipairs(recipe) do
   local d=type(k)=="string" and registry[k]
   if not d or d.role~=roles[i] or d.input~=input then return nil,"incompatible_component_"..i end
   plan.components[i]={id=roles[i],kind=k,input=d.input,output=d.output}
   if i>1 then plan.links[i-1]={from=roles[i-1],to=roles[i],type=d.input} end
   input=d.output
  end
  return plan
 end
 function M.recipe(calibration,policy) return {"bearing",calibration,policy,"discrete_drive"} end
 function M.decide(recipe,s,o)
  local plan,why=M.compile(recipe);if not plan then return nil,why end
  -- Same checked decision semantics as the existing in-world composite.
  return memory.choose(memory.compile(plan.components[2].kind,plan.components[3].kind),s,o)
 end
 function M.recruit(s)
  local sign=memory.sign(s)
  if not sign then return nil,"insufficient_calibration_evidence" end
  -- Minimal supported recipe: no compensation for normal, learned sign for reverse.
  return M.recipe(sign==1 and "fixed" or "adaptive","seek")
 end
 local function intervene(action,reversed)
  if reversed then if action=="right" then return "left" elseif action=="left" then return "right" end end
  return action
 end
 local goals={{x=0,y=0,z=4},{x=4,y=0,z=0},{x=-4,y=0,z=0},{x=0,y=0,z=-4},{x=3,y=0,z=3},{x=-3,y=0,z=3},{x=3,y=0,z=-3},{x=-3,y=0,z=-3}}
 local function calibrate(reversed)
  local s=memory.new();local p,yaw={x=0,y=0,z=0},0
  for _,a in ipairs({"right","left"}) do
   local q,y=drive.advance(p,yaw,intervene(a,reversed));y=drive.wrap(y)
   s=memory.update(s,a,yaw,y);p,yaw=q,y
  end
  return s
 end
 local function trial(recipe,s,goal,reversed)
  local p,yaw={x=0,y=0,z=0},0;local steps=0
  for i=1,80 do
   local o=drive.observe(p,yaw,goal)
   local a=M.decide(recipe,s,o)
   if not a or a=="stop" then break end
   p,yaw=drive.advance(p,yaw,intervene(a,reversed));yaw=drive.wrap(yaw);steps=steps+1
  end
  local o=drive.observe(p,yaw,goal)
  return {reached=o.distance<=.4,steps=steps,residual=o.distance}
 end
 function M.campaign()
  local out={}
  for _,reversed in ipairs({false,true}) do
   local s=calibrate(reversed)
   for _,kind in ipairs({"fixed","adaptive","recruited","idle"}) do
    local recipe=kind=="recruited" and M.recruit(s) or M.recipe(kind=="adaptive" and "adaptive" or "fixed",kind=="idle" and "idle" or "seek")
    local r={condition=reversed and "reversed" or "normal",controller=kind,memory=recipe[2],reached=0,trials=#goals,actions=0,residual=0,training_actions=2}
    for _,g in ipairs(goals) do local t=trial(recipe,s,g,reversed);if t.reached then r.reached=r.reached+1 end;r.actions=r.actions+t.steps;r.residual=r.residual+t.residual end
    r.residual=r.residual/#goals;out[#out+1]=r
   end
  end
  return out
 end
 function M.selftest()
  local r={};local p=M.compile(M.recipe("adaptive","seek"));r.typed=p and #p.links==3 and p.links[2].type=="calibrated"
  r.wrong_role=not M.compile({"bearing","seek","fixed","discrete_drive"})
  r.unknown=not M.compile({"bearing","shell","seek","discrete_drive"})
  r.extra=not M.compile({"bearing","fixed","seek","discrete_drive",bad=true})
  local cat=M.catalog();cat.bearing.role="bad";r.copy=M.catalog().bearing.role=="sensor"
  r.abstain=not M.recruit(memory.new())
  r.normal=M.recruit(calibrate(false))[2]=="fixed"
  r.reversed=M.recruit(calibrate(true))[2]=="adaptive"
  local c=M.campaign();r.baseline=c[1].reached==8 and c[5].reached<c[1].reached
  r.adaptation=c[2].reached==8 and c[6].reached==8
  r.recruitment=c[3].reached==8 and c[7].reached==8
  r.idle=c[4].reached==0 and c[8].reached==0
  return r
 end
 return M
end
