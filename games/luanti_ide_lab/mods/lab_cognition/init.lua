local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local drive=dofile(mt.get_modpath("lab_machines").."/drive.lua")
local composite=dofile(mt.get_modpath(mt.get_current_modname()).."/composite.lua")(model,drive)
local archive=dofile(mt.get_modpath(mt.get_current_modname()).."/archive.lua")(model,composite)
local store=mt.get_mod_storage()
local db=archive.empty()
local archive_ready=true
local raw=store:get_string("mind_checkpoints_v1")
if raw~="" then
 local ok,decoded=pcall(mt.parse_json,raw)
 local restored=ok and archive.validate(decoded)
 if restored then db=restored else archive_ready=false end
end
local function commit_archive(nextdb)
 if not archive_ready then return nil,"archive unavailable; original data preserved" end
 if not nextdb then return nil,"invalid archive" end
 local ok,encoded=pcall(mt.write_json,nextdb)
 if not ok or type(encoded)~="string" or encoded=="" then return nil,"serialization failed" end
 local wrote=pcall(store.set_string,store,"mind_checkpoints_v1",encoded)
 if not wrote or store:get_string("mind_checkpoints_v1")~=encoded then
  archive_ready=false;return nil,"storage write uncertain; further writes disabled"
 end
 db=nextdb;return true
end
local esc=mt.formspec_escape
local sessions={}
local seq=0
local session=tostring(os.time()).."-"..mt.get_us_time()
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function log(event,d)
 seq=seq+1;d=d or {};d.stage="COGNITION";d.build="LAB-015";d.session=session;d.seq=seq;d.event=event
 mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
end
local function state(name)
 if not sessions[name] then sessions[name]={body="rover",addon="none",calibration="adaptive",policy="seek",memory=model.new(),trace="No observations yet.",offset=3,reverse=false} end
 return sessions[name]
end
local function form(name,kind)
 log("form_open",{kind=kind});local s=state(name)
 s.form="lab_cognition:"..session..":"..seq;s.screen=kind;return s.form
end
local function close(name,s) mt.close_formspec(name,s.form);s.form=nil end
local function dropdown(x,y,w,key,options,current)
 local labels={};local index=1
 for i,v in ipairs(options) do labels[i]=esc(v);if v==current then index=i end end
 return "dropdown["..x..","..y..";"..w..",.8;"..key..";"..table.concat(labels,",")..";"..index.."]"
end
local function button(x,y,w,key,label)
 return "button["..x..","..y..";"..w..",.8;"..key..";"..esc(label).."]"
end
local function area(x,y,w,h,label,value)
 return "textarea["..x..","..y..";"..w..","..h..";;"..esc(label)..";"..esc(value).."]"
end
local tutorial,build,cognition,nursery
local nursery_results
local lessons={
 {"Welcome to your world","Walk, build and experiment in a spatial operating system. The desktop (/os) opens all applications. Your inventory contains helpful tools. Nothing external is required."},
 {"Start with a body","A body is a collection of connected parts. Choose a rover, mech or crane. A rover can carry a crane on its named rear mount. The guided workshop makes these connections for you."},
 {"Put it into the world","Save a design, face clear level ground and deploy it. Close the window to see it. Right-click a part to operate it. A design is reusable; a deployed machine is one instance."},
 {"Give your body a mind","The cognition bench connects a bearing sensor, calibration memory, decision policy and actuator. Select a nearby body, set a target, then observe and step. Two consistent turn observations let adaptive memory select a steering correction. Recruit from evidence chooses the supported memory component. The research nursery runs an independent simulator comparison."},
 {"Explore and invent","Use /lab for signal graphs, /routes for external objects, /pipeline for transformations and /labstatus for automatic checks. The advanced constructor remains available from /os. Come back to this tutorial whenever you want."}
}
tutorial=function(name)
 if not allowed(name) then return end
 local s=state(name);local meta=mt.get_player_by_name(name):get_meta()
 local i=math.max(1,math.min(#lessons,meta:get_int("lab_tutorial_page_v1")));s.page=i
 local f=form(name,"tutorial")
 local fs="formspec_version[4]size[12,8]label[.5,.4;WELCOME | Guided discovery "..i.."/"..#lessons.."]"..
 area(.5,1.2,11,4.1,lessons[i][1],lessons[i][2])..
 button(.5,5.6,3,"previous","Previous")..button(3.8,5.6,3,"next","Next")..button(7.1,5.6,4.4,"activity",i<=3 and "Try guided construction" or (i==4 and "Try cognition" or "Open desktop"))..
 button(.5,6.7,3,"later","Continue later")..button(7.1,6.7,4.4,"finish","Finish / skip tutorial")
 mt.show_formspec(name,f,fs)
end
build=function(name)
 if not allowed(name) then return end
 local s=state(name);local f=form(name,"build")
 local desc={rover="Six parts: chassis, cabin, four wheels.",mech="Eight parts: torso, head, arms, legs and feet.",crane="Four parts: base, rotating turret, boom, sliding extension."}
 local fs="formspec_version[4]size[14,10]label[.5,.4;Guided construction | No coordinates or anchor IDs needed]"..
 "label[.5,1.15;1. Choose a body]"..dropdown(.5,1.7,5,"body",{"rover","mech","crane"},s.body)..
 "label[7,1.15;2. Choose an attachment]"..dropdown(7,1.7,6,"addon",s.body=="rover" and {"none","crane"} or {"none"},s.addon)..
 area(.5,2.9,13,1.8,"Assembly description",desc[s.body]..(s.addon=="crane" and " Crane attachment fits the rover rear mount only." or ""))..
 button(.5,5.1,4,"save","3. Save design")..button(5,5.1,4,"deploy","4. Deploy saved design")..
 area(.5,6.2,13,1.8,"Selected design / guidance",(s.design and "Saved "..s.design.."\n" or "")..(s.message or "Choose a body, optionally add crane, save, face clear ground and deploy."))..
 button(.5,8.8,3,"tutorial","Tutorial")..button(3.8,8.8,3.4,"cognition","Give it a mind")..button(7.5,8.8,3,"advanced","Machine workshop").."button_exit[10.8,8.8;2.7,.8;quit;Close]"
 mt.show_formspec(name,f,fs)
end
local function current(name,s)
 if not s.machine then return nil,"Select a nearby body." end
 return lab_machines.observe(name,s.machine)
end
local function restore_mind(name,s)
 if not archive_ready then return nil,"Archive unavailable; original data preserved." end
 local o,why=current(name,s);if not o then return nil,why end
 local r,err=archive.get(db,s.machine,o.design,o.revision)
 if not r then return nil,err end
 s.memory=r.memory;s.calibration=r.recipe[2];s.policy=r.recipe[3];s.reverse=r.reverse;s.goal=nil
 log("mind_restored",{body=s.machine,checkpoint_revision=r.body_revision,body_revision=o.revision})
 return true,"Saved mind restored. Set a new target; no motion resumed."
end
local function select_body(name,s,id)
 s.machine=id;s.goal=nil;s.memory=model.new();s.calibration="adaptive";s.policy="seek";s.reverse=false
 if id then local ok,msg=restore_mind(name,s);s.trace=ok and msg or "New working mind: "..tostring(msg)
 else s.trace="Select or build a nearby body." end
end
cognition=function(name)
 if not allowed(name) then return end
 local s=state(name);local nearby=lab_machines.nearby(name);local ids,labels={},{}
 for _,v in ipairs(nearby) do ids[#ids+1]=v.id;labels[#labels+1]=v.id.." "..v.title end
 local index=1;local found=false
 for i,id in ipairs(ids) do if id==s.machine then index=i;found=true end end
 if not found and s.machine~=ids[1] then select_body(name,s,ids[1]) end
 s.ids=ids;local f=form(name,"cognition")
 local sign=model.sign(s.memory);local info="Evidence: normal "..s.memory.positive.." | reversed "..s.memory.negative.." | no movement "..s.memory.unknown.."\nSelected calibration: "..(sign==1 and "normal" or (sign==-1 and "reversed" or "unknown (needs two consistent turns)"))
 local o=s.goal and s.machine and lab_machines.goal_observation(name,s.machine,s.goal)
 if o then info=info..string.format("\nTarget distance %.2f nodes | bearing %.2f rad",o.distance,o.bearing) end
 local options={};for i,v in ipairs(labels) do options[i]=esc(v) end
 if #options==0 then options[1]="No nearby machine" end
 local saved=s.machine and db.records[s.machine]
 local fs="formspec_version[4]size[15,13.5]label[.5,.4;Cognition composites | Inspectable sensor-to-action circuit]"..
 "dropdown[.5,1.3;7,.8;machine;"..table.concat(options,",")..";"..index..";true]"..button(8,1.3,3,"build","Build a body")..
 "label[.5,2.55;Sensor: target bearing -> Memory -> Policy -> Actuator: discrete drive]"..
 dropdown(.5,3.1,4.5,"calibration",{"adaptive","fixed"},s.calibration)..dropdown(5.3,3.1,4,"policy",{"seek","idle"},s.policy)..
 "checkbox[10,3.2;reverse;Reverse steering;"..tostring(s.reverse).."]"..
 button(.5,4.3,3.3,"target","Set target ahead")..button(4.1,4.3,3.3,"probe","Probe turn")..button(7.7,4.3,3.3,"step","Decision step")..button(11.3,4.3,3.2,"reset","Reset memory")..
 area(.5,5.5,14,2.4,"Composite state",info)..
 area(.5,8.1,14,2.25,"Last observation / action",s.trace)..
 button(.5,10.7,3.3,"save_mind","Save mind")..button(4,10.7,3.3,"restore_mind","Restore saved")..
 "label[7.7,10.95;"..esc(not archive_ready and "Archive unavailable" or (saved and "Checkpoint exists" or "No saved checkpoint")).."]"..
 button(.5,12.1,2.6,"tutorial","Tutorial")..button(3.3,12.1,3.7,"recruit","Recruit from evidence")..button(7.2,12.1,3.7,"nursery","Research nursery").."button_exit[11.5,12.1;3,.8;quit;Close]"
 mt.show_formspec(name,f,fs)
end
local function open(name,fn) if not allowed(name) then return false end;fn(name);return true end
for _,v in ipairs({{"tutorial","Guided tutorial","First-run lessons and practical activities.",tutorial},{"guided_build","Guided construction","Choose a body and compatible attachment; save and deploy.",build},{"cognition","Cognition composites","Compose a sensor, memory, policy and actuator; calibrate steering with evidence.",cognition}}) do
 local fn=v[4];lab_desktop.register(v[1],v[2],v[3],function(name)return open(name,fn)end)
end
mt.register_chatcommand("tutorial",{description="Open or resume guided tutorial",func=function(name)return open(name,tutorial)end})
mt.register_chatcommand("build",{description="Open guided construction",func=function(name)return open(name,build)end})
mt.register_chatcommand("cognition",{description="Open cognition composites",func=function(name)return open(name,cognition)end})
mt.register_on_joinplayer(function(player)
 if not mt.is_singleplayer() then return end
 local name=player:get_player_name()
 if player:get_meta():get_int("lab_tutorial_done_v1")==0 then
  -- Wait until startup diagnostics have had their first opportunity to run.
  mt.after(16,function()
   local p=mt.get_player_by_name(name)
   if p and allowed(name) and p:get_meta():get_int("lab_tutorial_done_v1")==0 and not sessions[name] then
    tutorial(name)
   end
  end)
 end
end)
mt.register_on_player_receive_fields(function(player,id,f)
 if id:sub(1,#"lab_cognition:")~="lab_cognition:" then return false end
 local name=player:get_player_name();local s=sessions[name]
 if not allowed(name) or not s or s.form~=id then return true end
 local screen=s.screen
 if f.quit then s.form=nil;return true end
 if screen=="tutorial" then
  local meta=player:get_meta()
  if f.finish then meta:set_int("lab_tutorial_done_v1",1);close(name,s);return true
  elseif f.later then close(name,s);return true
  elseif f.previous or f.next then meta:set_int("lab_tutorial_page_v1",math.max(1,math.min(#lessons,s.page+(f.next and 1 or -1))))
  elseif f.activity then close(name,s);if s.page<=3 then build(name) elseif s.page==4 then cognition(name) else lab_desktop.open(name) end;return true end
  tutorial(name);return true
 elseif screen=="build" then
  if f.body=="rover" or f.body=="mech" or f.body=="crane" then if s.body~=f.body then s.design=nil end;s.body=f.body end
  if f.addon=="none" or (f.addon=="crane" and s.body=="rover") then if s.addon~=f.addon then s.design=nil end;s.addon=f.addon end
  if s.body~="rover" and s.addon~="none" then s.addon="none";s.design=nil end
  if f.tutorial then close(name,s);tutorial(name);return true
  elseif f.cognition then close(name,s);cognition(name);return true
  elseif f.advanced then close(name,s);lab_machines.open(name);return true
  elseif f.save then local k,why=lab_machines.guided_create(name,s.body,s.addon);s.design=k;s.message=k and "Design saved. If needed, close, face clear level space, reopen /build, then Deploy." or tostring(why)
  elseif f.deploy then
   if not s.design then s.message="Save this design first."
   else local k,why=lab_machines.guided_deploy(name,s.design);s.message=tostring(why);if k then select_body(name,s,k);close(name,s);mt.chat_send_player(name,"Machine "..k.." deployed. Right-click it, or /cognition.");return true end end
  end
  build(name);return true
 elseif screen=="cognition" then
  if f.tutorial then close(name,s);tutorial(name);return true
  elseif f.build then close(name,s);build(name);return true
  elseif f.desktop then close(name,s);lab_desktop.open(name);return true end
  local index=tonumber(f.machine)
  if index and s.ids[index] and s.ids[index]~=s.machine then select_body(name,s,s.ids[index]);cognition(name);return true end
  if f.calibration=="fixed" or f.calibration=="adaptive" then s.calibration=f.calibration end
  if f.policy=="seek" or f.policy=="idle" then s.policy=f.policy end
  if f.reverse=="true" or f.reverse=="false" then
   local reversed=f.reverse=="true"
   if reversed~=s.reverse then s.memory=model.new();s.trace="Actuator mapping changed; old calibration invalidated. Probe twice again." end
   s.reverse=reversed
  end
  if f.restore_mind then
   local ok,why=restore_mind(name,s);s.trace=tostring(why)
  elseif f.save_mind then
   local o,why=current(name,s)
   if not o then s.trace=tostring(why)
   elseif not archive_ready then s.trace="Archive unavailable; original data preserved."
   else
    local nextdb,err=archive.put(db,s.machine,{design=o.design,body_revision=o.revision,reverse=s.reverse,recipe=composite.recipe(s.calibration,s.policy),memory=s.memory})
    local ok,msg;if nextdb then ok,msg=commit_archive(nextdb) else msg=err end
    s.trace=ok and "Mind checkpoint saved. Reset memory and save to replace it with a clean checkpoint." or tostring(msg)
    if ok then log("mind_saved",{body=s.machine,body_revision=o.revision}) end
   end
  elseif f.nursery then close(name,s);nursery(name);return true
  elseif f.recruit then
   local recipe,why=composite.recruit(s.memory)
   if recipe then s.calibration=recipe[2];s.policy=recipe[3];s.trace="Recruited "..recipe[2].." memory and seek policy from measured turn evidence.";log("recruited",{body=s.machine,calibration=s.calibration,positive=s.memory.positive,negative=s.memory.negative})
   else s.trace="Cannot recruit yet: "..tostring(why)..". Probe twice." end
  elseif f.reset then s.memory=model.new();s.trace="Calibration memory reset."
  elseif f.target or f.probe or f.step then
   local o,why=current(name,s)
   if not o then s.trace=tostring(why)
   elseif f.target then
    s.goal={x=o.position.x-math.sin(o.yaw)*3,y=o.position.y,z=o.position.z+math.cos(o.yaw)*3}
    s.trace="Target fixed three nodes ahead. Turn or move the body, then use Decision step."
   else
    local action,reason
    if f.probe then action="right"
    elseif not s.goal then reason="Set target first."
    else local observation=lab_machines.goal_observation(name,s.machine,s.goal);action,reason=composite.decide(composite.recipe(s.calibration,s.policy),s.memory,observation) end
    if not action or action=="stop" then s.trace=action=="stop" and "Policy chose STOP." or tostring(reason)
    else
     local applied=action
     if s.reverse then if action=="right" then applied="left" elseif action=="left" then applied="right" end end
     local ok,err=lab_machines.guided_step(name,s.machine,o.revision,applied)
     local after=ok and lab_machines.observe(name,s.machine)
     if after then
      if action=="left" or action=="right" then local updated=model.update(s.memory,action,o.yaw,after.yaw);if updated then s.memory=updated end end
      s.trace=string.format("Requested %s | applied %s\nYaw before %.3f, after %.3f\nRevision %d -> %d",action,applied,o.yaw,after.yaw,o.revision,after.revision)
      log("observed_action",{body=s.machine,action=action,applied=applied,before_yaw=o.yaw,after_yaw=after.yaw,before_revision=o.revision,revision=after.revision,calibration=s.calibration,policy=s.policy,intervention=s.reverse,positive=s.memory.positive,negative=s.memory.negative,unknown=s.memory.unknown,selected_sign=model.sign(s.memory)})
     else s.trace="Action not confirmed: "..tostring(err or "observation unavailable") end
    end
   end
  end
  cognition(name);return true
 elseif screen=="nursery" then
  if f.rerun then nursery_results=nil;nursery(name)
  elseif f.cognition then close(name,s);cognition(name)
  elseif f.desktop then close(name,s);lab_desktop.open(name) end
  return true
 end
 return true
end)
mt.register_on_leaveplayer(function(p)sessions[p:get_player_name()]=nil end)
mt.register_on_mods_loaded(function()
 local p,n=0,0
 for k,v in pairs(model.selftest()) do n=n+1;if v==true then p=p+1 end;log("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)


-- Reusable, trusted mod API. Recipes are inert; execution returns a proposed
-- action only. There is no authority to move a machine through this API.
lab_cognition={catalog=composite.catalog,compile=composite.compile,decide=composite.decide,recruit=composite.recruit,new_memory=model.new,observe_turn=model.update}
nursery=function(name)
 if not allowed(name) then return end
 if not nursery_results then nursery_results=composite.campaign() end
 local f=form(name,"nursery")
 local lines={"Steering  |  Controller  |  Memory  |  Success  |  Actions"}
 for _,r in ipairs(nursery_results) do
  lines[#lines+1]=string.format("%s | %s | %s | %d/%d | %d",r.condition,r.controller,r.memory,r.reached,r.trials,r.actions)
 end
 local fs="formspec_version[4]size[15,11]label[.5,.4;Research nursery | Evidence-driven composite selection]"..
 area(.5,1.2,14,1.8,"Experiment design","Two calibration turns per steering condition, then eight fixed evaluation targets per controller. Memory is frozen during evaluation. Same motion equations as the machines; no terrain or neural network.")..
 area(.5,3.3,14,4.5,"64 reference trials",table.concat(lines,"\n"))..
 area(.5,8,14,1.5,"Interpretation","The recruited controller selects a fixed memory module for normal steering or adaptive memory for reversed steering. This is a bounded hypothesis-selection baseline, not structural neural growth.")..
 button(.5,10,3.1,"rerun","Repeat study")..button(3.9,10,3.5,"cognition","Try on body")..button(7.7,10,3,"desktop","Desktop").."button_exit[11,10;3.5,.8;quit;Close]"
 mt.show_formspec(name,f,fs)
end
lab_desktop.register("nursery","Research nursery","Run a repeatable component-selection and steering-intervention experiment.",function(name) return open(name,nursery) end)
mt.register_chatcommand("nursery",{description="Open cognitive composite research nursery",func=function(name)return open(name,nursery)end})
mt.register_on_mods_loaded(function()
 local p,n=0,0
 local function report(event,d)
  seq=seq+1;d.stage="COMPOSITES";d.build="LAB-015";d.session=session;d.seq=seq;d.event=event
  mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
 end
 for k,v in pairs(composite.selftest()) do n=n+1;if v==true then p=p+1 end;report("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 report("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
 nursery_results=composite.campaign()
 for _,r in ipairs(nursery_results) do report("study_summary",r) end
end)


-- Model tests plus serialization through the actual Luanti JSON codec.
mt.register_on_mods_loaded(function()
 local tests=archive.selftest()
 local empty=mt.write_json(archive.empty())
 tests.engine_empty_json=type(empty)=="string" and archive.validate(mt.parse_json(empty))~=nil
 local fixture=archive.put(archive.empty(),"m2",{design="d1",body_revision=2,reverse=true,recipe=composite.recipe("adaptive","seek"),memory={version=1,positive=0,negative=2,unknown=0}})
 local encoded=mt.write_json(fixture)
 local decoded=type(encoded)=="string" and mt.parse_json(encoded)
 local roundtrip=decoded and archive.get(decoded,"m2","d1",3)
 tests.engine_checkpoint_json=roundtrip~=nil and roundtrip~=false and model.sign(roundtrip.memory)==-1
 tests.saved_archive_valid=archive_ready
 local p,n=0,0
 local function report(event,d)
  seq=seq+1;d.stage="MIND_ARCHIVE";d.build="LAB-015";d.session=session;d.seq=seq;d.event=event
  mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
 end
 for k,v in pairs(tests) do n=n+1;if v==true then p=p+1 end;report("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 report("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
