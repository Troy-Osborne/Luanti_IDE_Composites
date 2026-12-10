local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local storage=mt.get_mod_storage()
local enabled={echo=true,uppercase=true,increment=true,double=true}
local running=false
local busy=false
local owner=nil
local epoch=0
local latest="No objects processed."
local forms={}
local drafts={}
local route_index={echo=1,uppercase=2,increment=3,double=4}
local history={}
local seq=0
local session=tostring(os.time()).."-"..mt.get_us_time()
local esc=mt.formspec_escape
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil and mt.check_player_privs(name,{luanti_ide_access=true}) end
local function log(event,d)
 seq=seq+1;d=d or {};d.stage="ROUTES";d.build="LAB-011";d.session=session;d.seq=seq;d.event=event
 mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
end
local function note(s)
 latest=s;history[#history+1]=s;if #history>12 then table.remove(history,1) end
end
local function request(name,mode,cap,args,callback)
 local encoded=next(args) and mt.write_json(args) or "{}"
 if not encoded then return nil,"encode_failed" end
 return luanti_ide.request_capability(name,mode,cap,encoded,callback)
end
local function process(o)
 local r,why=model.process(o,enabled)
 if r then return r end
 if type(o)=="table" and type(o.id)=="string" and #o.id<=80 and o.id:match("^[A-Za-z0-9_-]+$") then return {id=o.id,status="rejected",value=why} end
end
local function poll()
 if busy or not running or not owner or not allowed(owner) then return end
 local name=owner;local ticket=epoch
 busy=true
 local ok,why=request(name,"read","objects.next",{},function(status,res)
  if ticket~=epoch then busy=false;return end
  if status~="ok" or type(res)~="table" then busy=false;running=false;note("Mailbox unavailable: "..tostring(status));return end
  if res.available==false then busy=false;return end
  if res.available~=true or type(res.object)~="table" or type(res.object.route)~="string" or type(res.object.destination)~="string" then busy=false;running=false;note("Invalid mailbox envelope; stopped.");return end
  local r=process(res.object)
  if not r then busy=false;running=false;note("Malformed mailbox object; stopped.");return end
  local sent,err=request(name,"invoke","objects.complete",r,function(s,v)
   busy=false
   if ticket~=epoch then return end
   if s=="ok" and type(v)=="table" and v.id==r.id then
    note(r.id.." | "..r.status.." | "..res.object.route.." -> "..res.object.destination)
    log("object_completed",{status=r.status,route=res.object.route})
   else running=false;note("Completion uncertain/rejected; stopped. Inspect mailbox before restart.") end
  end)
  if not sent then busy=false;running=false;note("Completion not sent: "..tostring(err)) end
 end)
 if not ok then busy=false;if why~="bridge_busy" then running=false;note("Mailbox unavailable: "..tostring(why)) end end
end
local function show(name,message)
 if not allowed(name) then return end
 local draft=drafts[name] or {route="increment",value="41"};drafts[name]=draft
 local form="lab_routes:"..session..":"..(seq+1);log("form_open",{});forms[name]=form
 local fs="formspec_version[4]size[15,11]label[.4,.35;Object exchange | Spatial routing console]"..
 "label[.4,.9;"..esc(running and "External polling enabled (one object at a time)" or "External polling stopped; local test always available").."]"..
 "checkbox[.5,1.6;echo;Echo;"..tostring(enabled.echo).."]checkbox[3.5,1.6;uppercase;Uppercase;"..tostring(enabled.uppercase).."]"..
 "checkbox[7,1.6;increment;Increment;"..tostring(enabled.increment).."]checkbox[10.5,1.6;double;Double;"..tostring(enabled.double).."]"..
 "button[.5,2.4;3,.8;start;Start mailbox]button[3.8,2.4;3,.8;stop;Stop mailbox]button[7.1,2.4;3,.8;refresh;Refresh]"..
 "dropdown[.5,3.7;3.6,.8;route;echo,uppercase,increment,double;"..route_index[draft.route].."]field[4.5,3.7;9.8,.8;value;Local object value;"..esc(draft.value).."]"..
 "button[.5,4.6;4,.8;test;Process local object]button[5,4.6;4,.8;confirm;Confirm UI]"..
 "textarea[.5,5.7;14,3.2;;Recent routing events;"..esc(table.concat(history,"\n")).."]"..
 "label[.5,9.25;"..esc((message or latest):sub(1,160)).."]"..
 "button[.5,10;3,.7;desktop;Desktop]button_exit[11,10;3.5,.7;close;Close]"
 mt.show_formspec(name,form,fs)
end
lab_desktop.register("routes","Object exchange","Route external or native typed objects through selected transformations.",function(name) show(name);return true end)
mt.register_chatcommand("routes",{description="Open spatial object routing console",func=function(name) if not allowed(name) then return false,"Local IDE access required." end;show(name);return true end})
mt.register_on_player_receive_fields(function(player,form,f)
 if form:sub(1,#"lab_routes:")~="lab_routes:" then return false end
 local name=player:get_player_name()
 if not allowed(name) or forms[name]~=form then return true end
 if f.quit then forms[name]=nil;return true end
 if f.desktop then forms[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name);return true end
 local draft=drafts[name] or {route="increment",value="41"};drafts[name]=draft
 if route_index[f.route] then draft.route=f.route end
 if type(f.value)=="string" and #f.value<=1024 then draft.value=f.value end
 for k in pairs(enabled) do if f[k]=="true" or f[k]=="false" then enabled[k]=f[k]=="true" end end
 if f.start then if not busy then epoch=epoch+1;running=true;owner=name;note("Mailbox polling armed.") else note("Wait for outstanding request.") end
 elseif f.stop then running=false;epoch=epoch+1;note("Stopped. In-flight completion may already have reached host.")
 elseif f.test then
  local k=(draft.route=="increment" or draft.route=="double") and "integer" or "text"
  local v=draft.value;if k=="integer" then v=tonumber(v) end
  local r=process({id="local-test",route=draft.route,kind=k,value=v,destination="local"})
  note(r and ("Local result: "..r.status.." | "..tostring(r.value):sub(1,100)) or "Invalid local object")
 elseif f.confirm then log("manual_ui_confirmed",{});note("UI confirmed.") end
 show(name);return true
end)
local elapsed=0
mt.register_globalstep(function(dt)
 elapsed=elapsed+dt;if elapsed<1 then return end;elapsed=0;poll()
end)
mt.register_on_leaveplayer(function(p)
 local n=p:get_player_name();forms[n]=nil;drafts[n]=nil
 if owner==n then running=false;owner=nil;epoch=epoch+1 end
end)
mt.register_on_mods_loaded(function()
 local p,n=0,0
 for k,v in pairs(model.selftest()) do n=n+1;if v==true then p=p+1 end;log("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)


-- LAB-012 local composition bench; editable pipelines never change external
-- mailbox route semantics. All submitted values are inert and bounded.
local pipeline=dofile(mt.get_modpath(mt.get_current_modname()).."/pipeline.lua")
local pipes={}
local ops={"identity","increment","double","uppercase"}
local indices={identity=1,increment=2,double=3,uppercase=4}
local function pipe_show(name)
 if not allowed(name) then return end
 local p=pipes[name] or {kind="integer",value="20",steps={"increment","double","identity"},result="Choose three steps and Run."};pipes[name]=p
 local form="lab_pipeline:"..session..":"..(seq+1);log("pipeline_open",{});p.form=form
 local fs="formspec_version[4]size[15,10]label[.4,.4;Pipeline laboratory | Local composition]"..
 "label[.4,1;Input -> transform 1 -> transform 2 -> transform 3 -> result]"..
 "dropdown[.4,1.7;3,.8;kind;integer,text;"..(p.kind=="integer" and 1 or 2).."]"..
 "field[3.8,1.7;10.7,.8;input;Object value;"..esc(p.value).."]"
 for i=1,3 do
  local x=.4+(i-1)*4.8
  fs=fs.."label["..x..",2.8;Stage "..i.."]dropdown["..x..",3.3;4.5,.8;step"..i..";"..table.concat(ops,",")..";"..indices[p.steps[i]].."]"
 end
 fs=fs.."button[.4,4.3;3.5,.8;run;Run pipeline]button[4.2,4.3;3.5,.8;reset;Reset example]"..
 "textarea[.4,5.4;14.1,3.3;;Intermediate values and outcome;"..esc(p.result).."]"..
 "button[.4,9;3,.7;routes;Object exchange]button[3.7,9;3,.7;desktop;Desktop]button_exit[11,9;3.5,.7;close;Close]"
 mt.show_formspec(name,form,fs)
end
lab_desktop.register("pipeline","Pipeline laboratory","Compose three typed local operations and inspect intermediate results.",function(name) pipe_show(name);return true end)
mt.register_chatcommand("pipeline",{description="Compose and test a three-stage local route",func=function(name) if not allowed(name) then return false,"Local IDE access required." end;pipe_show(name);return true end})
mt.register_on_player_receive_fields(function(player,form,f)
 if form:sub(1,#"lab_pipeline:")~="lab_pipeline:" then return false end
 local name=player:get_player_name();local p=pipes[name]
 if not allowed(name) or not p or p.form~=form then return true end
 if f.quit then p.form=nil;return true end
 if f.desktop then p.form=nil;mt.close_formspec(name,form);lab_desktop.open(name);return true end
 if f.routes then p.form=nil;mt.close_formspec(name,form);show(name);return true end
 if f.kind=="integer" or f.kind=="text" then p.kind=f.kind end
 if type(f.input)=="string" and #f.input<=1024 then p.value=f.input end
 for i=1,3 do local v=f["step"..i];if indices[v] then p.steps[i]=v end end
 if f.reset then p.kind="integer";p.value="20";p.steps={"increment","double","identity"};p.result="Example reset."
 elseif f.run then
  local value=p.value;if p.kind=="integer" then value=tonumber(value) end
  local result,why,partial=pipeline.run(p.kind,value,p.steps)
  local lines={}
  for _,row in ipairs(result and result.trace or partial or {}) do lines[#lines+1]=row.step..". "..row.operation.." => "..tostring(row.value) end
  lines[#lines+1]=result and ("Output: "..tostring(result.value)) or ("Rejected: "..tostring(why))
  p.result=table.concat(lines,"\n")
  log("pipeline_run",{status=result and "ok" or "rejected"})
 end
 pipe_show(name);return true
end)
mt.register_on_leaveplayer(function(p) pipes[p:get_player_name()]=nil end)
mt.register_on_mods_loaded(function()
 local p,n=0,0
 for k,v in pairs(pipeline.selftest()) do n=n+1;if v==true then p=p+1 end;log("pipeline_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 seq=seq+1
 local d={stage="PIPELINE",build="LAB-012",session=session,seq=seq,event="auto_summary",passed=p,required=n,status=p==n and "PASS" or "FAIL"}
 mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
end)
