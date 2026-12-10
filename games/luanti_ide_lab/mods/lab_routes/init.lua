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
  if not res.available then busy=false;return end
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
 local form="lab_routes:"..session..":"..(seq+1);log("form_open",{});forms[name]=form
 local fs="formspec_version[4]size[15,11]label[.4,.35;Object exchange | Spatial routing console]"..
 "label[.4,.9;"..esc(running and "External polling enabled (one object at a time)" or "External polling stopped; local test always available").."]"..
 "checkbox[.5,1.6;echo;Echo;"..tostring(enabled.echo).."]checkbox[3.5,1.6;uppercase;Uppercase;"..tostring(enabled.uppercase).."]"..
 "checkbox[7,1.6;increment;Increment;"..tostring(enabled.increment).."]checkbox[10.5,1.6;double;Double;"..tostring(enabled.double).."]"..
 "button[.5,2.4;3,.8;start;Start mailbox]button[3.8,2.4;3,.8;stop;Stop mailbox]button[7.1,2.4;3,.8;refresh;Refresh]"..
 "dropdown[.5,3.7;3.6,.8;route;echo,uppercase,increment,double;3]field[4.5,3.7;9.8,.8;value;Local object value;41]"..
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
 for k in pairs(enabled) do if f[k]=="true" or f[k]=="false" then enabled[k]=f[k]=="true" end end
 if f.start then if not busy then epoch=epoch+1;running=true;owner=name;note("Mailbox polling armed.") else note("Wait for outstanding request.") end
 elseif f.stop then running=false;epoch=epoch+1;note("Stopped. In-flight completion may already have reached host.")
 elseif f.test then
  local k=(f.route=="increment" or f.route=="double") and "integer" or "text"
  local v=k=="integer" and tonumber(f.value) or f.value
  local r=process({id="local-test",route=f.route,kind=k,value=v,destination="local"})
  note(r and ("Local result: "..r.status.." | "..tostring(r.value):sub(1,100)) or "Invalid local object")
 elseif f.confirm then log("manual_ui_confirmed",{});note("UI confirmed.") end
 show(name);return true
end)
local elapsed=0
mt.register_globalstep(function(dt)
 elapsed=elapsed+dt;if elapsed<1 then return end;elapsed=0;poll()
end)
mt.register_on_leaveplayer(function(p)
 local n=p:get_player_name();forms[n]=nil
 if owner==n then running=false;owner=nil;epoch=epoch+1 end
end)
mt.register_on_mods_loaded(function()
 local p,n=0,0
 for k,v in pairs(model.selftest()) do n=n+1;if v==true then p=p+1 end;log("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
