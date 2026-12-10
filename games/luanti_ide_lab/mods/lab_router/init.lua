local mt=minetest
local path=mt.get_modpath(mt.get_current_modname())
local model=dofile(path.."/model.lua")
local ui=dofile(path.."/forms.lua")
local storage=mt.get_mod_storage()
local session=(tostring(os.time()).."-"..tostring(mt.get_us_time())):gsub("[^%w_.%-]","_")
local seq=0
local ready=true
local configs,forms,previews={}, {}, {}
local worker,pending,journal,projection=nil,false,nil,nil
local observed=nil
local last="Paused. Save a route, then Start polling."
local function log(event,d)
    seq=seq+1;d=d or {};d.stage="ROUTER";d.build="LAB-011";d.session=session;d.seq=seq;d.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
end
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil and mt.check_player_privs(name,{luanti_ide_access=true}) end
local function store(key,v)
    local encoded=v and mt.write_json(v) or ""
    if type(encoded)~="string" then ready=false;return false end
    local ok=pcall(storage.set_string,storage,key,encoded)
    if not ok or storage:get_string(key)~=encoded then ready=false;return false end
    return true
end
local function valid_journal(j)
    return type(j)=="table" and model.name(j.id) and model.name(j.route) and model.name(j.destination)
        and (j.outcome=="processed" or j.outcome=="rejected") and type(j.result)=="string" and #j.result<=8192
        and type(j.trace)=="string" and #j.trace<=256 and j.trace:match("^[%w_.:>%-]+$")~=nil
end
local raw=storage:get_string("routes")
if raw~="" then
    local ok,v=pcall(mt.parse_json,raw)
    if not ok or type(v)~="table" or v.version~=1 or (v.configs~=nil and type(v.configs)~="table") then ready=false
    else local n=0;for k,c in pairs(v.configs or {}) do
        n=n+1;local clean=model.config(c)
        if n>64 or not model.name(k) or not clean then ready=false;break end
        configs[k]=clean
    end end
end
raw=storage:get_string("journal")
if raw~="" then
    local ok,v=pcall(mt.parse_json,raw)
    if ok and valid_journal(v) then journal=v else ready=false end
end
local function config(k) return configs[k] or {route="laboratory",steps={"increment","double","identity"}} end
local function save_config(k,c)
    if not ready then return false,"storage unavailable" end
    local n=0;for _ in pairs(configs) do n=n+1 end
    if n>=64 and not configs[k] then return false,"route limit" end
    local old=configs[k];configs[k]=c
    if not store("routes",{version=1,configs=configs}) then configs[k]=old;return false,"storage uncertain" end
    return true
end
local function encode(v) return mt.write_json(v) end
local function observe(name,op,obj)
    if not allowed(name) then return nil,"operator_unavailable" end
    if op=="machine_pose" then
        if type(obj.machine)~="string" or not obj.machine:match("^m%d+$") then return nil,"expected_machine_id" end
        return lab_machines.observe(name,obj.machine)
    elseif op=="node_at" then
        local p={x=obj.x,y=obj.y,z=obj.z}
        for _,v in pairs({"x","y","z"}) do if type(p[v])~="number" or p[v]%1~=0 or math.abs(p[v])>29900 then return nil,"invalid_position" end end
        local player=mt.get_player_by_name(name)
        if vector.distance(player:get_pos(),p)>8 or mt.is_protected(p,name) then return nil,"position_not_granted" end
        local n=mt.get_node_or_nil(p);if not n or n.name=="ignore" then return nil,"unloaded" end
        return {kind="node_observation",x=p.x,y=p.y,z=p.z,name=n.name}
    end
end
local function process(name,c,raw)
    return model.process(raw,c.steps,mt.parse_json,encode,function(op,obj) return observe(name,op,obj) end)
end
local function stop(reason)
    worker=nil;last=reason;log("route_paused",{})
end
local show,inspect
local function remove_projection()
    if projection and projection:get_pos() then projection:remove() end;projection=nil
end
mt.register_entity("lab_router:parcel",{
    initial_properties={physical=false,collide_with_objects=false,pointable=true,static_save=false,visual="cube",visual_size={x=.42,y=.42,z=.42},textures={"[fill:16x16:#28B5B5","[fill:16x16:#28B5B5","[fill:16x16:#28B5B5","[fill:16x16:#28B5B5","[fill:16x16:#28B5B5","[fill:16x16:#28B5B5"},glow=6},
    on_activate=function(self) self.age=0 end,
    on_step=function(self,dt) self.age=self.age+dt;if self.age>15 then self.object:remove() end end,
    on_rightclick=function(self,player)
        if player and player:is_player() and self.key and allowed(player:get_player_name()) then inspect(player:get_player_name(),self.key) end
    end
})
local function visual(w,phase)
    -- Optional physical projection near a placed desktop station, never overwrite terrain.
    if not w or not w.key then return end
    local s=lab_desktop.snapshot().stations[w.key]
    if not s then return end
    local p={x=s.position.x+1,y=s.position.y+1,z=s.position.z}
    local n=mt.get_node_or_nil(p)
    if not n or n.name~="air" or mt.is_protected(p,w.name) then return end
    remove_projection()
    local obj=mt.add_entity(p,"lab_router:parcel")
    if obj then
        local lua=obj:get_luaentity()
        if lua then lua.key=w.key;obj:set_properties({nametag=phase.." | "..w.config.route});projection=obj else obj:remove() end
    end
end
local function call(w,mode,op,args,done)
    if pending then return end
    local encoded=mt.write_json(args)
    if type(encoded)~="string" or #encoded>16384 then stop("Request too large; journal retained.");return end
    pending=true
    local ok,why=luanti_ide.request_capability(w.name,mode,"mailbox."..op,encoded,function(status,value)
        pending=false
        if worker~=w then return end
        local success=pcall(done,status,value)
        if not success then stop("Response handling failed; inspect debug.txt. Journal retained.") end
    end)
    if not ok then pending=false;if why~="bridge_busy" then stop("Bridge unavailable: "..tostring(why)..". Journal retained.") end end
end
local function tick(w)
    if journal then
        local j=journal
        if j.route~=w.config.route then stop("Select the journal's route before resuming.");return end
        call(w,"invoke","complete",{id=j.id,route=j.route,outcome=j.outcome,result=j.result,trace=j.trace},function(status,r)
            if status~="ok" or type(r)~="table" or r.available~=true or r.id~=j.id or r.route~=j.route or r.destination~=j.destination or r.outcome~=j.outcome or r.result~=j.result or r.trace~=j.trace then
                stop("Completion not confirmed ("..status.."). Journal retained; restart route to retry exact completion.");return
            end
            if not store("journal",nil) then stop("Storage uncertain after confirmed completion.");return end
            journal=nil;last="Completed "..j.id.." -> "..j.destination
            log("packet_completed",{id=j.id,route=j.route,destination=j.destination,outcome=j.outcome})
            visual(w,"Output")
        end)
    else
        call(w,"read","pull",{route=w.config.route},function(status,r)
            if status~="ok" or type(r)~="table" or type(r.available)~="boolean" then stop("Pull unavailable ("..status..").");return end
            if not r.available then last="Waiting for objects on "..w.config.route;return end
            if not model.name(r.id) or r.route~=w.config.route or not model.name(r.destination) or r.state~="pending" or type(r.payload)~="string" or #r.payload>8192 then stop("Invalid packet from bridge.");return end
            visual(w,"Processing")
            local value,why=process(w.name,w.config,r.payload)
            local trace=table.concat(w.config.steps,">")
            local j={id=r.id,route=r.route,destination=r.destination,outcome=value and "processed" or "rejected",result=value or encode({error=why or "invalid_payload"}),trace=trace}
            -- Leave enough room for the outer JSON and the existing capability client's limit.
            local probe=encode({id=j.id,route=j.route,outcome=j.outcome,result=j.result,trace=j.trace})
            if not probe or #probe>16384 then j.outcome="rejected";j.result='{"error":"encoded_result_too_large"}' end
            if not valid_journal(j) or not store("journal",j) then stop("Cannot record completion; no result sent.");return end
            journal=j;observed={id=j.id,route=j.route,destination=j.destination,input=r.payload,result=j.result,trace=j.trace,outcome=j.outcome};last="Processed "..j.id.."; waiting for delivery."
            log("packet_processed",{id=j.id,route=j.route,destination=j.destination,outcome=j.outcome})
        end)
    end
end
local elapsed=0
mt.register_globalstep(function(dt)
    if not worker then elapsed=0;return end
    if not ready or not allowed(worker.name) then stop("Operator disconnected or storage unavailable.");return end
    elapsed=elapsed+dt
    if elapsed>=2 and not pending then elapsed=0;tick(worker) end
end)
local example='{"kind":"integer","value":4}'
show=function(name,k,message)
    if not allowed(name) then return end
    local c=config(k);local v=previews[name] or {payload=example,destination="client",result="No preview yet."}
    local form="lab_router:"..session..":"..(seq+1);log("form_open",{});forms[name]={form=form,key=k}
    local b=ui.new(mt.formspec_escape,16,12.8)
    b.label(.4,.35,"Object router | "..k)
     .label(.4,.95,worker and ("Running: "..worker.config.route) or "Worker paused")
     .field(.4,1.8,6,0.8,"route","Ingress route",c.route)
     .field(6.7,1.8,5.3,.8,"destination","Return destination (manual submit)",v.destination)
     .button(12.3,1.8,3.2,.8,"save","Save route")
     .label(.4,2.65,"Ordered processing stages (left to right)")
     .dropdown(.4,3.1,4.8,.8,"step1",model.operations,c.steps[1])
     .dropdown(5.6,3.1,4.8,.8,"step2",model.operations,c.steps[2])
     .dropdown(10.8,3.1,4.8,.8,"step3",model.operations,c.steps[3])
     .area(.4,4.4,7.5,3.1,"payload","Input JSON",v.payload)
     .area(8.2,4.4,7.4,3.1,"","Preview result",v.result)
     .button(.4,7.8,3.6,.8,"preview","Preview locally")
     .button(4.2,7.8,3.6,.8,"submit","Submit to bridge")
     .button(8.1,7.8,3.5,.8,"start","Start polling")
     .button(11.9,7.8,3.6,.8,"stop","Pause")
     .area(.4,8.9,15.2,1.6,"","Transport status",(message or last).."\n"..(journal and ("Saved completion: "..journal.id.." | "..journal.route.." -> "..journal.destination) or "No unsent completion journal."))
     .label(.4,10.75,"Processing continues with the form closed. Pause before changing an active route.")
     .button(.4,11.55,3,.8,"refresh","Refresh")
     .button(3.6,11.55,3,.8,"confirm","Confirm UI")
     .button(6.8,11.55,2.5,.8,"desktop","Desktop")
     .button(9.5,11.55,2.8,.8,"inspect","Inspect parcel")
     .button(12.5,11.55,3,.8,"close","Close",true)
     .tip("preview","Uses the selected stages locally; does not contact the host.")
     .tip("submit","Queues the input at the host; the configured route worker will process it.")
     .tip("start","Explicitly starts a single local-world worker. Stops on errors or logout.")
    mt.show_formspec(name,form,b.build())
end
lab_desktop.register("router","Object router","Build a processing route and exchange named objects with other processes.",function(name,c) show(name,c.station or ("project-"..(c.project or "default")));return true end)
mt.register_chatcommand("router",{description="Open the object transport workbench",func=function(name) if not allowed(name) then return false,"Local privilege required." end;show(name,"console");return true end})
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,#"lab_router:")~="lab_router:" then return false end
    local name=player:get_player_name();local a=forms[name]
    if not a or a.form~=form or not allowed(name) then return true end
    if f.quit then forms[name]=nil;return true end
    if f.desktop then forms[name]=nil; mt.close_formspec(name,form);lab_desktop.open(name);return true end
    local actions=0
    for _,key in ipairs({"save","preview","submit","start","stop","refresh","confirm","inspect"}) do if f[key] then actions=actions+1 end end
    if actions~=1 then return true end
    forms[name]=nil
    local k=a.key;local message
    if f.inspect then inspect(name,k);return true end
    local v=previews[name] or {payload=example,destination="client",result="No preview yet."}
    if type(f.payload)=="string" and #f.payload<=8192 then v.payload=f.payload end
    if model.name(f.destination) then v.destination=f.destination end
    previews[name]=v
    local c,why=model.config({route=f.route,steps={f.step1,f.step2,f.step3}})
    if f.stop then stop("Paused by operator; pending completion retained.");message=last
    elseif f.confirm then log("manual_ui_confirmed",{});message="Confirmed."
    elseif f.refresh then message=last
    elseif not ready then message="Saved state unavailable; preserve the world and log."
    elseif f.preview then
        if not c then message=why
        elseif type(f.payload)~="string" or #f.payload>8192 then message="Invalid input size."
        else
            local ok,parsed=pcall(mt.parse_json,f.payload)
            if not ok or (parsed==nil and not f.payload:match("^%s*null%s*$")) then message="Input must be valid JSON."
            else local value,err=process(name,c,f.payload);v.result=value or ("Rejected: "..tostring(err));message="Local preview; no host changes." end
        end
    elseif f.save or f.start then
        if worker or pending then message="Pause and wait for outstanding request before editing or starting."
        elseif not c then message=why
        elseif f.start and journal and journal.route~=c.route then message="Resume the saved completion route first: "..journal.route
        else
            local ok,err=save_config(k,c);message=err
            if ok then
                if f.start then worker={name=name,key=k,config=c};last="Polling "..c.route;log("route_started",{route=c.route});message=last
                else message="Route saved." end
            end
        end
    elseif f.submit then
        if pending then message="Request in flight."
        elseif not c or not model.name(f.destination) or type(f.payload)~="string" or #f.payload>8192 then message="Invalid route, destination or payload."
        else
            local id="world-"..session.."-"..(seq+1)
            local args=encode({id=id,route=c.route,destination=f.destination,payload=f.payload})
            if not args or #args>16384 then message="Encoded packet too large."
            else
                pending=true
                local ok,err=luanti_ide.request_capability(name,"invoke","mailbox.submit",args,function(status,r)
                    pending=false;last="Submit "..id..": "..status
                    if allowed(name) then mt.chat_send_player(name,last..". Refresh to view status.") end
                    log("manual_submit",{id=id,status=status})
                end)
                if not ok then pending=false;message=err else message="Submitted "..id.."; refresh after response." end
            end
        end
    end
    show(name,k,message);return true
end)
mt.register_on_leaveplayer(function(player)
    local n=player:get_player_name();forms[n]=nil;previews[n]=nil
    if worker and worker.name==n then stop("Operator left.") end;remove_projection()
end)
mt.register_on_mods_loaded(function()
    local tests=model.selftest()
    local result=model.process(example,{"increment","double","identity"},mt.parse_json,encode)
    local value=result and mt.parse_json(result)
    tests.engine_codec=type(value)=="table" and value.value==10
    local b=ui.new(mt.formspec_escape,4,4);b.label(1,1,"a]b;c");tests.forms_builder=b.build():find(mt.formspec_escape("a]b;c"),1,true)~=nil
    local p,n=0,0;for k,v in pairs(tests) do n=n+1;if v==true then p=p+1 end;log("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
    log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
log("boot",{ready=ready,journal_present=journal~=nil})

local inspectors={}
inspect=function(name,k)
    if not allowed(name) then return end
    local v=observed
    local b=ui.new(mt.formspec_escape,16,11)
    local form="lab_router_inspect:"..session..":"..(seq+1)
    log("inspect_open",{});inspectors[name]={form=form,key=k}
    b.label(.4,.4,"Latest processed parcel | session-only")
     .area(.4,1.1,15.2,1.5,"","Envelope",v and (v.id.." | "..v.route.." -> "..v.destination.."\n"..v.trace.." | "..v.outcome) or "No parcel processed in this session.")
     .area(.4,3,7.5,6,"","Input JSON",v and v.input or "")
     .area(8.2,3,7.4,6,"","Output JSON",v and v.result or "")
     .button(.4,9.7,3,.8,"back","Router")
     .button(12,9.7,3.5,.8,"close","Close",true)
    mt.show_formspec(name,form,b.build())
end
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,#"lab_router_inspect:")~="lab_router_inspect:" then return false end
    local name=player:get_player_name();local a=inspectors[name]
    if not a or a.form~=form or not allowed(name) then return true end
    if f.quit or f.back then inspectors[name]=nil end
    if f.back and not f.quit then show(name,a.key) end
    return true
end)
mt.register_on_leaveplayer(function(player) inspectors[player:get_player_name()]=nil end)
lab_router={open=function(name) show(name,"console") end}
