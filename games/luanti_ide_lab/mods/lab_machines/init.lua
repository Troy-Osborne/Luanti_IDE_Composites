-- Logical machine records are authoritative; temporary entities are views.
local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local drive=dofile(mt.get_modpath(mt.get_current_modname()).."/drive.lua")
local path=mt.get_modpath(mt.get_current_modname())
local recipe=dofile(path.."/recipe.lua")(model)
local lab
local storage=mt.get_mod_storage()
local db={version=1,next_id=1,designs={},machines={}}
local ready=true
local forms,views={},{}
local esc=mt.formspec_escape
local session=tostring(os.time()).."-"..mt.get_us_time()
local seq=0
local function log(event,d)
    seq=seq+1;d=d or {};d.stage="MACHINES";d.build="LAB-021";d.session=session;d.seq=seq;d.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(d))
    if lab_diagnostics then lab_diagnostics.record(d) end
end
local function count(t) local c=0 for _ in pairs(t) do c=c+1 end return c end
local function copy(v) if type(v)~="table" then return v end local c={} for k,x in pairs(v) do c[k]=copy(x) end return c end
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function finite(v,m) return type(v)=="number" and v==v and math.abs(v)<=m end
local function valid_id(k,prefix,next_id)
    if type(k)~="string" or not k:match("^"..prefix.."%d+$") then return false end
    local n=tonumber(k:sub(2));return n and n>=1 and n<next_id and k==prefix..n
end
local function restore(v)
    if type(v)~="table" or v.version~=1 or not finite(v.next_id,1e9) or v.next_id<1 or v.next_id%1~=0 then return nil end
    local d,m=v.designs,v.machines;if d==nil then d={} end;if m==nil then m={} end
    if type(d)~="table" or type(m)~="table" or count(d)>16 or count(m)>4 then return nil end
    local clean={version=1,next_id=v.next_id,designs={},machines={}}
    for k,b in pairs(d) do
        if not valid_id(k,"d",v.next_id) or type(b)~="table" or type(b.title)~="string" or #b.title>80 or b.title:find("%c") then return nil end
        local def=model.validate(b.blueprint);if not def then return nil end
        clean.designs[k]={title=b.title,blueprint=def}
    end
    for k,x in pairs(m) do
        if not valid_id(k,"m",v.next_id) or type(x)~="table" or not clean.designs[x.design] or not finite(x.revision,1e9) or x.revision<0 or x.revision%1~=0 then return nil end
        local u=x.controls;if u==nil then u={} end
        if not model.pose(clean.designs[x.design].blueprint,x.position,x.yaw,u) then return nil end
        clean.machines[k]={design=x.design,position=copy(x.position),yaw=x.yaw,controls=copy(u),revision=x.revision}
    end
    return clean
end
local raw=storage:get_string("machines")
local prior_digest=storage:get_string("shutdown_digest")
local prior_session=storage:get_string("shutdown_session")
if raw~="" and prior_digest~="" and prior_session~="" and prior_session~=session and mt.sha1 then
    log("restart_digest",{status=mt.sha1(raw)==prior_digest and "PASS" or "FAIL",previous_session=prior_session})
end
if raw~="" then
    local ok,v=pcall(mt.parse_json,raw)
    local clean=ok and restore(v)
    if clean then db=clean else ready=false;log("restore_failed",{}) end
end
local function commit(next)
    if not ready then return nil,"saved_data_unavailable" end
    local clean=restore(next);if not clean then return nil,"invalid_state" end
    local ok,s=pcall(mt.write_json,clean)
    if not ok or not s then return nil,"encode_failed" end
    local saved=pcall(storage.set_string,storage,"machines",s)
    if not saved or storage:get_string("machines")~=s then
        ready=false;return nil,"storage_uncertain"
    end
    db=clean;return true
end
local function add_design(b,title)
    local clean,why=model.validate(b)
    if not clean then return nil,why end
    if count(db.designs)>=16 then return nil,"design_limit" end
    local next=copy(db);local k="d"..next.next_id;next.next_id=next.next_id+1
    next.designs[k]={title=title,blueprint=clean}
    local ok,e=commit(next);if not ok then return nil,e end
    log("design_created",{id=k,parts=count(clean.parts)});return k
end
local function pose(m)
    return model.pose(db.designs[m.design].blueprint,m.position,m.yaw,m.controls)
end
local function box(p)
    local c,s=math.abs(math.cos(p.yaw)),math.abs(math.sin(p.yaw))
    local hx=(p.size.x*c+p.size.z*s)/2
    local hz=(p.size.x*s+p.size.z*c)/2
    return {min={x=p.position.x-hx,y=p.position.y-p.size.y/2,z=p.position.z-hz},
            max={x=p.position.x+hx,y=p.position.y+p.size.y/2,z=p.position.z+hz}}
end
local function envelope(poses)
    local a={min={x=math.huge,y=math.huge,z=math.huge},max={x=-math.huge,y=-math.huge,z=-math.huge}}
    for _,p in pairs(poses) do local b=box(p);for _,k in ipairs({"x","y","z"}) do a.min[k]=math.min(a.min[k],b.min[k]);a.max[k]=math.max(a.max[k],b.max[k]) end end
    return a
end
local function overlaps(a,b)
    for _,k in ipairs({"x","y","z"}) do if a.max[k]<=b.min[k] or b.max[k]<=a.min[k] then return false end end
    return true
end
local function clear_space(name,poses,exclude)
    if not poses then return nil,"invalid_pose" end
    local a=envelope(poses)
    for k,m in pairs(db.machines) do if k~=exclude then
        local p=pose(m);if p and overlaps(a,envelope(p)) then return nil,"another_machine" end
    end end
    for _,p in pairs(poses) do
        local b=box(p)
        for _,k in ipairs({"x","y","z"}) do if b.min[k]<-29999 or b.max[k]>29999 then return nil,"world_limit" end end
        for x=math.floor(b.min.x+.5+1e-6),math.floor(b.max.x+.5-1e-6) do
            for y=math.floor(b.min.y+.5+1e-6),math.floor(b.max.y+.5-1e-6) do
                for z=math.floor(b.min.z+.5+1e-6),math.floor(b.max.z+.5-1e-6) do
                    local q={x=x,y=y,z=z};local n=mt.get_node_or_nil(q)
                    if not n or n.name~="air" or mt.is_protected(q,name) then return nil,"blocked_or_unloaded_space" end
                end
            end
        end
    end
    return true
end
local colors={frame="#65788C",armor="#D8DEE7",wheel="#303942",cab="#4CA5BA",actuator="#D7A748",tool="#B47744"}
local show
local function clear_view(id)
    local v=views[id];views[id]=nil
    if v then for _,o in pairs(v) do if o:get_pos() then o:remove() end end end
end
mt.register_entity("lab_machines:part",{
    initial_properties={physical=false,collide_with_objects=false,pointable=true,static_save=false,visual="cube",visual_size={x=.75,y=.75,z=.75},textures={"[fill:16x16:#65788C","[fill:16x16:#65788C","[fill:16x16:#65788C","[fill:16x16:#65788C","[fill:16x16:#65788C","[fill:16x16:#65788C"}},
    on_activate=function(self) self.age=0 end,
    on_step=function(self,dt)
        if not self.machine then self.age=(self.age or 0)+dt;if self.age>2 then self.object:remove() end
        elseif not views[self.machine] or views[self.machine][self.part]~=self.object or not db.machines[self.machine] then self.object:remove() end
    end,
    on_rightclick=function(self,player)
        if not player or not player:is_player() then return end
        local name=player:get_player_name();local m=db.machines[self.machine]
        if allowed(name) and m and views[self.machine] and views[self.machine][self.part]==self.object and vector.distance(player:get_pos(),self.object:get_pos())<=8 then
            if db.designs[m.design].title=="HQ Landship" and lab_machines.open_hq then lab_machines.open_hq(name)
            else show(name,m.design,self.machine,"Machine selected.") end
        end
    end
})
local function project(id)
    local m=db.machines[id];if not m then clear_view(id);return false end
    local poses=pose(m);if not poses then return false end
    local v=views[id] or {};views[id]=v
    for part,p in pairs(poses) do
        local o=v[part]
        if not o or not o:get_pos() then
            o=mt.add_entity(p.position,"lab_machines:part")
            if not o then clear_view(id);return false end
            v[part]=o
            local lua=o:get_luaentity()
            if not lua then clear_view(id);return false end
            lua.machine=id;lua.part=part
            local t="[fill:16x16:"..colors[p.role].."^[fill:12x2:2,2:#253746"
            local sx,sy,sz=p.size.x/2,p.size.y/2,p.size.z/2
            o:set_properties({visual_size=p.size,textures={t,t,t,t,t,t},selectionbox={-sx,-sy,-sz,sx,sy,sz},collisionbox={-sx,-sy,-sz,sx,sy,sz},nametag=part==db.designs[m.design].blueprint.core and id.." | "..db.designs[m.design].title or ""})
        end
        o:set_pos(p.position);o:set_yaw(-p.yaw)
    end
    return true
end
local function deploy(name,design)
    if not db.designs[design] then return nil,"unknown_design" end
    if count(db.machines)>=4 then return nil,"machine_limit_pack_one_first" end
    local player=mt.get_player_by_name(name);local start=player:get_pos();local d=player:get_look_dir()
    local h=math.sqrt(d.x*d.x+d.z*d.z);if h<.15 then return nil,"look_horizontally" end
    local b=db.designs[design].blueprint
    local zero=model.pose(b,{x=0,y=0,z=0},0,{})
    local floor=envelope(zero).min.y
    local m={design=design,position={x=start.x+7*d.x/h,y=start.y+.15-floor,z=start.z+7*d.z/h},yaw=0,controls={},revision=0}
    local ok,why=clear_space(name,pose(m));if not ok then return nil,why end
    local next=copy(db);local id="m"..next.next_id;next.next_id=next.next_id+1;next.machines[id]=m
    local saved,e=commit(next);if not saved then return nil,e end
    local rendered=project(id);log("deployed",{id=id,design=design,projection=rendered==true})
    return id,rendered and "Deployed. Right-click a part to operate." or "Saved; projection pending. Move nearby and refresh."
end
local function operate(name,id,expected,action,joint,amount)
    local old=db.machines[id];local player=mt.get_player_by_name(name)
    if not old or not player or vector.distance(player:get_pos(),old.position)>14 then return nil,"approach_machine_first" end
    if old.revision~=expected then return nil,"stale_revision" end
    local target=copy(old)
    if action=="forward" or action=="back" or action=="left" or action=="right" then
        local q,y=drive.advance(old.position,old.yaw,action)
        if not q then return nil,y end
        target.position=q;target.yaw=y
    elseif action=="joint" then
        if not finite(amount,1) then return nil,"joint_value_minus_one_to_one" end
        local found=false
        for _,j in ipairs(db.designs[old.design].blueprint.joints) do if j.id==joint and j.kind~="fixed" then found=true end end
        if not found then return nil,"unknown_moving_joint" end
        target.controls[joint]=amount
    else return nil,"unknown_action" end
    -- Conservative sampled AABB checks, not continuous collision detection.
    local steps=action=="joint" and math.max(1,math.ceil(math.abs(amount-(old.controls[joint] or 0))*16)) or 4
    for s=1,steps do
        local t=s/steps;local trial=copy(old)
        for _,k in ipairs({"x","y","z"}) do trial.position[k]=old.position[k]+(target.position[k]-old.position[k])*t end
        trial.yaw=(old.yaw+(target.yaw-old.yaw)*t+math.pi)%(2*math.pi)-math.pi
        if action=="joint" then trial.controls[joint]=(old.controls[joint] or 0)+(amount-(old.controls[joint] or 0))*t end
        local ok,why=clear_space(name,pose(trial),id);if not ok then return nil,why end
    end
    target.yaw=(target.yaw+math.pi)%(2*math.pi)-math.pi;target.revision=old.revision+1
    local next=copy(db);next.machines[id]=target
    local ok,why=commit(next);if not ok then return nil,why end
    project(id);log("operation",{id=id,action=action,revision=target.revision});return true
end
local function first(t) local a={} for k in pairs(t) do a[#a+1]=k end;table.sort(a);return a[1] end
local function lines()
    local a={}
    for k,b in pairs(db.designs) do a[#a+1]=k.." | "..b.title.." | "..count(b.blueprint.parts).." parts" end
    for k,m in pairs(db.machines) do a[#a+1]=k.." | "..m.design.." @ "..mt.pos_to_string(vector.round(m.position)) end
    table.sort(a);return table.concat(a,"\n")
end
show=function(name,design,id,message)
    if not allowed(name) then return end
    design=db.designs[design] and design or first(db.designs)
    id=db.machines[id] and id or first(db.machines)
    local m=db.machines[id];local b=db.designs[design];local details={}
    if b then
        for k,p in pairs(b.blueprint.parts) do
            local anchors={};for a in pairs(p.anchors) do anchors[#anchors+1]=a end;table.sort(anchors)
            details[#details+1]=k.." ["..table.concat(anchors,",").."]"
        end;table.sort(details)
    end
    if m then for _,j in ipairs(db.designs[m.design].blueprint.joints) do if j.kind~="fixed" then details[#details+1]="Joint "..j.id.." ("..j.kind.."): "..tostring(m.controls[j.id] or 0) end end end
    local form="lab_machines:"..session..":"..(seq+1);log("form_open",{});forms[name]={form=form,design=design,id=id,revision=m and m.revision}
    local fs="formspec_version[4]size[17,12.8]label[0.4,0.35;Machine workshop | Create - Compose - Deploy - Operate]"..
        "textarea[0.4,1;7.8,3.2;;Saved designs and machines;"..esc(lines()).."]"..
        "textarea[8.5,1;8.1,3.2;;Parts / anchors / live joints;"..esc(table.concat(details,"\n")).."]"..
        "dropdown[0.4,4.5;3.2,0.8;preset;rover,mech,crane;1]button[3.8,4.5;3.6,0.8;new;New design]"..
        "field[7.7,4.5;5.3,0.8;draft;Constructor draft key;project-p1]button[13.3,4.5;3.3,0.8;import;Import draft]"..
        "field[0.4,5.65;2.4,0.8;design;Design ID;"..esc(design or "").."]field[3,5.65;2.4,0.8;addon;Addon design;]field[5.6,5.65;3.2,0.8;parent;Parent part;core]"..
        "field[9,5.65;2.4,0.8;anchor;Anchor;rear_mount]field[11.6,5.65;2.4,0.8;child_anchor;Addon anchor;bottom]field[14.2,5.65;2.4,0.8;prefix;Prefix;addon]"..
        "button[0.4,6.55;3.6,0.8;select;Select IDs]button[4.2,6.55;4.4,0.8;compose;Compose new design]button[8.8,6.55;3.5,0.8;deploy;Deploy ahead]"..
        "field[0.4,7.75;2.7,0.8;machine;Machine ID;"..esc(id or "").."]button[3.3,7.75;2.3,0.8;forward;Forward]button[5.8,7.75;2.3,0.8;back;Back]"..
        "button[8.3,7.75;2.3,0.8;left;Turn left]button[10.8,7.75;2.3,0.8;right;Turn right]button[13.3,7.75;3.3,0.8;pack;Pack machine]"..
        "field[0.4,8.85;4.7,0.8;joint;Moving joint ID;turret]field[5.3,8.85;3.6,0.8;amount;Motion -1 to 1;0.5]button[9.1,8.85;3.5,0.8;actuate;Move joint]"..
        "textarea[0.4,9.85;16.2,1.35;;Guidance;"..esc(message or (ready and "New design creates a reusable template. Compose keeps originals. Deploy in clear space; Select IDs or right-click a machine. Pack removes the instance, not the design. Kinematic motion only." or "Storage unavailable; no mutation permitted.")).."]"..
        "button[0.4,11.65;3,0.8;confirm;Confirm UI]button[3.6,11.65;3,0.8;desktop;Desktop]button_exit[13.6,11.65;3,0.8;close;Close]"
    mt.show_formspec(name,form,fs)
end
lab_machines={open=function(name) show(name);return true end}
lab_desktop.register("machines","Machine workshop","Design, compose, deploy and operate persistent kinematic machines.",lab_machines.open)
mt.register_chatcommand("machines",{description="Open the machine workshop",func=function(name) if not allowed(name) then return false,"Local singleplayer only." end;show(name);return true end})
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,#"lab_machines:research:")=="lab_machines:research:" then return false end
    if form:sub(1,13)~="lab_machines:" then return false end
    local name=player:get_player_name();local a=forms[name]
    if not allowed(name) or not a or a.form~=form then return true end
    if f.quit then forms[name]=nil;return true end
    -- A dropdown change alone must not consume the operation ticket.
    if not (f.desktop or f.confirm or f.select or f.new or f.import or f.compose or f.deploy or f.pack or f.forward or f.back or f.left or f.right or f.actuate) then return true end
    forms[name]=nil
    if f.desktop then mt.close_formspec(name,form);lab_desktop.open(name);return true end
    local design,id=a.design,a.id;local message
    if f.confirm then log("manual_ui_confirmed",{});message="Confirmed."
    elseif f.select then
        design=db.designs[f.design] and f.design or design;id=db.machines[f.machine] and f.machine or id;message="Selected. Inspect parts and joints."
    elseif not ready then message="Saved data unavailable."
    elseif f.new then
        local b,why=model.preset(f.preset);local k
        if b then k,why=add_design(b,f.preset) end
        design=k or design;message=k and ("Saved "..k) or why
    elseif f.import then
        local b=lab_constructor.export_draft(f.draft or "");local k,why
        if b then k,why=add_design(b,"Imported draft") else why="Unknown draft; use the key in the constructor title." end
        design=k or design;message=k and ("Imported "..k) or why
    elseif f.compose then
        local b,c=db.designs[f.design],db.designs[f.addon]
        if not b or not c then message="Enter two saved design IDs."
        else
            local spec={version=1,base=f.design,mounts={{source=f.addon,parent=f.parent,
                anchor=f.anchor,child_anchor=f.child_anchor,prefix=f.prefix}}}
            local combined,why=recipe.compile(spec,function(key) return db.designs[key].blueprint end);local k
            if combined then k,why=add_design(combined,"Composite "..f.design.." + "..f.addon) end
            design=k or design;message=k and ("New composite "..k.."; originals retained.") or why
        end
    elseif f.deploy then
        local k,why=deploy(name,f.design);id=k or id;design=db.designs[f.design] and f.design or design;message=why
    elseif f.pack then
        local m=db.machines[id]
        if f.machine~=id or not m or m.revision~=a.revision or vector.distance(player:get_pos(),m.position)>14 then message="Select and approach the machine first."
        else local next=copy(db);next.machines[id]=nil;local ok,why=commit(next);if ok then clear_view(id);log("packed",{id=id});id=nil end;message=ok and "Machine packed; saved design retained." or why end
    else
        local action=f.forward and "forward" or f.back and "back" or f.left and "left" or f.right and "right" or f.actuate and "joint"
        if not action then return true end
        if f.machine~=id then message="Press Select IDs before operating."
        else local ok,why=operate(name,id,a.revision,action,f.joint,tonumber(f.amount));message=ok and "Motion applied." or why end
    end
    show(name,design,id,message);return true
end)
local elapsed=0
mt.register_globalstep(function(dt)
    elapsed=elapsed+dt;if elapsed<1 then return end;elapsed=0
    if not mt.is_singleplayer() then return end
    local player=mt.get_connected_players()[1]
    if not player then return end
    for id,m in pairs(db.machines) do
        if ready and vector.distance(player:get_pos(),m.position)<=24 then
            if not views[id] then
                local p=pose(m);if p and clear_space(player:get_player_name(),p,id) then if project(id) then log("projection_restored",{id=id}) end end
            else
                local missing=false;for _,o in pairs(views[id]) do if not o:get_pos() then missing=true;break end end
                if missing then project(id) end
            end
        else clear_view(id) end
    end
end)
mt.register_on_leaveplayer(function(player) forms[player:get_player_name()]=nil;for id in pairs(views) do clear_view(id) end end)
mt.register_on_mods_loaded(function()
    local r=model.selftest()
    local fixture={version=1,next_id=3,designs={d1={title="Fixture",blueprint=model.preset("crane")}},machines={m2={design="d1",position={x=0,y=2,z=0},yaw=0,revision=0,controls={}}}}
    local encoded=mt.write_json(fixture);local restored=encoded and restore(mt.parse_json(encoded))
    r.engine_json=restored~=nil and restored.machines.m2.design=="d1"
    local p,n=0,0;for k,v in pairs(r) do n=n+1;if v==true then p=p+1 end;log("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
    log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
log("boot",{ready=ready,restored=raw~="" and ready,designs=count(db.designs),machines=count(db.machines)})


-- Disposable actual-engine smoke: no fixture is written to mod storage.
local started=false
mt.register_on_joinplayer(function(player)
    if started or not mt.is_singleplayer() then return end
    started=true;local name=player:get_player_name()
    mt.after(14,function()
        if not allowed(name) or not ready then return end
        local p=mt.get_player_by_name(name):get_pos();local b=model.preset("rover")
        local design,id="fixture_design","fixture_machine"
        local test={design=design,yaw=0,controls={},revision=0}
        local old=db;local picked
        for _,d in ipairs({{8,0},{-8,0},{0,8},{0,-8},{10,0},{0,10}}) do
            local q={x=p.x+d[1],y=p.y+.8,z=p.z+d[2]}
            local q2={x=q.x,y=q.y,z=q.z+.5}
            if clear_space(name,model.pose(b,q,0,{})) and clear_space(name,model.pose(b,q2,0,{})) then picked=q;break end
        end
        if not picked then log("engine_projection",{status="INCOMPLETE",reason="no_clear_fixture_space"});return end
        local previous=storage:get_string("machines")
        local placed,moved=false,false
        local ok,why=pcall(function()
            db=copy(old);db.designs[design]={title="Temporary test",blueprint=b}
            test.position=picked;db.machines[id]=test
            placed=project(id)==true and count(views[id] or {})==6
            if placed then
                test.position={x=picked.x,y=picked.y,z=picked.z+.5}
                moved=project(id)==true
                local obj=views[id] and views[id].core;local actual=obj and obj:get_pos()
                moved=moved and actual~=nil and vector.distance(actual,test.position)<.05
            end
        end)
        local cleanup=pcall(clear_view,id);db=old
        local untouched=storage:get_string("machines")==previous
        log("engine_projection",{status=ok and placed and moved and cleanup and untouched and "PASS" or "FAIL",
            placed=placed,moved=moved,cleanup=cleanup,storage_untouched=untouched,reason=not ok and tostring(why):sub(1,200) or nil})
    end)
end)
mt.register_on_shutdown(function()
    local s=storage:get_string("machines")
    if ready and s~="" and mt.sha1 then
        storage:set_string("shutdown_digest",mt.sha1(s));storage:set_string("shutdown_session",session)
    end
    log("shutdown",{designs=count(db.designs),machines=count(db.machines),ready=ready})
end)


-- LAB-010: explicit, session-only control leases. The original operate() remains
-- the single mutation path, with revision, distance, protection and collision checks.
local pilots={}
local function stop_pilot(name,reason)
    local p=pilots[name];pilots[name]=nil
    if not p then return end
    local player=mt.get_player_by_name(name)
    if player and p.hud then player:hud_remove(p.hud) end
    if player then mt.chat_send_player(name,"Pilot released: "..reason) end
    log("pilot_end",{id=p.id,mode=p.mode,reason=reason,steps=p.steps})
end
local function start_pilot(name,id,goal)
    if not allowed(name) or not ready then return nil,"Local world and valid storage required." end
    local player=mt.get_player_by_name(name);local machine=db.machines[id]
    if not machine or vector.distance(player:get_pos(),machine.position)>12 then return nil,"Select an existing nearby machine ID." end
    if goal and (not drive.observe(machine.position,machine.yaw,goal) or vector.distance(machine.position,goal)>8) then return nil,"Target must be within 8 nodes of the machine." end
    lab.revoke(name,"pilot selected")
    stop_pilot(name,"new selection")
    local p={id=id,mode=goal and "assist" or "keyboard",goal=goal,steps=0,elapsed=0,idle=0,revision=machine.revision}
    local ok,h=pcall(player.hud_add,player,{hud_elem_type="text",position={x=.5,y=.82},alignment={x=0,y=0},text="PILOT "..id.." | hold Aux1 to enable | /pilot off",number=0xB7F5D8,scale={x=100,y=100}})
    if ok then p.hud=h end
    pilots[name]=p
    log("pilot_start",{id=id,mode=p.mode})
    return true,goal and "Assist ready. Hold Aux1 to move toward target. Release to pause. /pilot off to cancel." or "Pilot ready. Hold Aux1 + movement keys; release to pause. /pilot off to cancel. Your avatar still moves normally."
end
mt.register_chatcommand("pilot",{params="<machine ID|off>",description="Hold-to-enable nearby machine control",func=function(name,param)
    if param=="off" then stop_pilot(name,"operator cancelled");return true,"Pilot off." end
    if not param:match("^m%d+$") then return false,"Use /pilot m2 (your machine ID), or /pilot off." end
    return start_pilot(name,param)
end})
mt.register_chatcommand("navigate",{params="<machine ID> <world X> <world Z>",description="Bounded assisted navigation while holding Aux1",func=function(name,param)
    local id,x,z=param:match("^(m%d+)%s+(%-?[%d%.]+)%s+(%-?[%d%.]+)$")
    x,z=tonumber(x),tonumber(z)
    if not id or not finite(x,29990) or not finite(z,29990) or not db.machines[id] then return false,"Use /navigate m2 X Z (world coordinates)." end
    return start_pilot(name,id,{x=x,y=db.machines[id].position.y,z=z})
end})
mt.register_globalstep(function(dt)
    for name,p in pairs(pilots) do
        local player=mt.get_player_by_name(name);local machine=db.machines[p.id]
        if not player or not ready or not machine or not allowed(name) or vector.distance(player:get_pos(),machine.position)>12 then stop_pilot(name,"machine unavailable or too far")
        elseif machine.revision~=p.revision then stop_pilot(name,"machine changed outside this lease")
        else
            p.elapsed=p.elapsed+dt;p.idle=p.idle+dt
            if p.idle>=20 then stop_pilot(name,"idle timeout")
            elseif p.elapsed>=.4 then
                p.elapsed=0
                local c=player:get_player_control()
                local action
                if c.aux1 then
                    if p.mode=="assist" then
                        action=drive.choose(drive.observe(machine.position,machine.yaw,p.goal))
                    else action=drive.keys(c) end
                end
                if action=="stop" then stop_pilot(name,"target reached")
                elseif action then
                    local ok,why=operate(name,p.id,p.revision,action)
                    if not ok then stop_pilot(name,"blocked: "..tostring(why))
                    else
                        p.steps=p.steps+1;p.idle=0;p.revision=db.machines[p.id].revision
                        if p.steps>=80 then stop_pilot(name,"80-action limit") end
                    end
                end
            end
        end
    end
end)
mt.register_on_leaveplayer(function(player) stop_pilot(player:get_player_name(),"player left") end)
-- Trusted mod API: a defensive observation, never an external mutation grant.
function lab_machines.observe(name,id)
    if not allowed(name) or not ready then return nil,"unavailable" end
    local m=db.machines[id];local player=mt.get_player_by_name(name)
    if not m or vector.distance(player:get_pos(),m.position)>14 then return nil,"approach_machine_first" end
    return {version=1,machine=id,design=m.design,revision=m.revision,position=copy(m.position),yaw=m.yaw,joints=copy(m.controls),motion="kinematic"}
end

local research_forms={}
local function research(name)
    if not allowed(name) then return end
    local lines={"Fixed 8 targets per condition; 80 actions maximum; no terrain, physics or neural controller."}
    for _,r in ipairs(drive.campaign()) do
        lines[#lines+1]=string.format("%s: %d/%d reached | %d actions | mean residual %.3f",r.mode,r.reached,r.trials,r.steps,r.remaining)
    end
    local form="lab_machines:research:"..session..":"..(seq+1)
    log("research_open",{});research_forms[name]=form
    mt.show_formspec(name,form,"formspec_version[4]size[13,9]label[.4,.4;Embodiment lab | Sensor-action reference experiment]"..
        "textarea[.4,1.2;12.2,4.8;;Reference results;"..esc(table.concat(lines,"\n\n")).."]"..
        "textarea[.4,6.15;12.2,1.35;;Interpretation;Accurate feedback is a conventional controller baseline. Mirrored bearing and reversed steering test causal sensitivity. This is not an NSR result. /navigate applies the baseline to a real nearby machine while Aux1 is held.]"..
        "button[.4,8;3.1,.7;rerun;Repeat trials]button[3.7,8;3.1,.7;desktop;Desktop]button_exit[9.4,8;3.2,.7;close;Close]")
end
lab_desktop.register("embodiment","Embodiment lab","Compare sensor/actuator perturbations against a reproducible reference controller.",function(name) research(name);return true end)
mt.register_chatcommand("embody",{description="Open embodied control reference experiments",func=function(name) if not allowed(name) then return false,"Local only." end;research(name);return true end})
-- The workshop's broad prefix handler must not consume this sub-form.
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,#"lab_machines:research:")~="lab_machines:research:" then return false end
    local name=player:get_player_name()
    if not allowed(name) or research_forms[name]~=form then return true end
    if f.quit then research_forms[name]=nil
    elseif f.rerun then research(name)
    elseif f.desktop then research_forms[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name) end
    return true
end)
mt.register_on_leaveplayer(function(player) research_forms[player:get_player_name()]=nil end)
mt.register_on_mods_loaded(function()
    local checks=drive.selftest();local n,p=0,0
    local function report(event,data)
        seq=seq+1;data.stage="EMBODIMENT";data.build="LAB-010";data.session=session;data.seq=seq;data.event=event
        mt.log("action","[IDE-LAB] "..mt.write_json(data));if lab_diagnostics then lab_diagnostics.record(data) end
    end
    for k,v in pairs(checks) do n=n+1;if v==true then p=p+1 end;report("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
    report("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
    for _,r in ipairs(drive.campaign()) do report("reference_trial_summary",r) end
end)


-- Guided workbench uses the same validation, durable records and checked motion.
local function same(a,c)
    if type(a)~=type(c) then return false end
    if type(a)~="table" then return a==c end
    for x,v in pairs(a) do if not same(v,c[x]) then return false end end
    for x in pairs(c) do if a[x]==nil then return false end end
    return true
end
local function reuse_design(b,title)
    for k,d in pairs(db.designs) do
        if d.title==title and same(d.blueprint,b) then return k,"Existing matching design reused." end
    end
    return add_design(b,title)
end
function lab_machines.guided_create(name,kind,addon)
    if not allowed(name) or not ready then return nil,"unavailable" end
    local b,why=model.preset(kind)
    if not b then return nil,why end
    local title=kind
    if addon=="crane" then
        if kind~="rover" then return nil,"crane_mount_requires_rover" end
        b,why=recipe.compile({version=1,base=kind,mounts={{source="crane",parent="core",
            anchor="rear_mount",child_anchor="bottom",prefix="crane"}}},model.preset)
        if not b then return nil,why end
        title="Mobile crane"
    elseif addon~="none" then return nil,"unknown_addon" end
    return reuse_design(b,"Guided "..title)
end
function lab_machines.guided_deploy(name,id)
    if not allowed(name) or not ready then return nil,"unavailable" end
    return deploy(name,id)
end
function lab_machines.nearby(name)
    local out={}
    if not allowed(name) or not ready then return out end
    local p=mt.get_player_by_name(name):get_pos()
    for id,m in pairs(db.machines) do
        if vector.distance(p,m.position)<=12 then out[#out+1]={id=id,title=db.designs[m.design].title} end
    end
    table.sort(out,function(a,b)return a.id<b.id end);return out
end
function lab_machines.guided_step(name,id,revision,action)
    if not allowed(name) or not ready or pilots[name] then return nil,"release_pilot_first_or_unavailable" end
    if action~="forward" and action~="back" and action~="left" and action~="right" then return nil,"invalid_action" end
    return operate(name,id,revision,action)
end
function lab_machines.goal_observation(name,id,goal)
    local o,why=lab_machines.observe(name,id)
    if not o then return nil,why end
    return drive.observe(o.position,o.yaw,goal)
end


-- LAB-016: compact vehicle gallery and contextual controls. All mutation
-- delegates to the existing checked machine authority.
local gallery={
 {id="skiff",label="Survey Skiff",detail="9 parts. Survey mast with rotating scanner."},
 {id="crawler",label="Crane Crawler",detail="10 parts. Wide tracks, turret and extending boom."},
 {id="walker",label="Hexapod Utility Walker",detail="15 parts. Six independent horizontal hip joints. No walking simulation."},
 {id="landship",label="Modular Landship",detail="15 parts. Drive, lab and cargo sections; rotating antenna."},
 {id="rover",label="Starter Rover",detail="6 parts. Compact reference body."}
}
local gallery_forms={}
local function gallery_show(name,selected,machine,joint,message)
 if not allowed(name) then return end
 selected=math.max(1,math.min(#gallery,selected or 1))
 local entries=lab_machines.nearby(name)
 local ids,labels={},{};local idx=1
 for i,v in ipairs(entries) do ids[i]=v.id;labels[i]=esc(v.id.." | "..v.title);if v.id==machine then idx=i end end
 machine=ids[idx]
 local m=machine and db.machines[machine]
 local joints,jnames={},{};local ji=1
 if m then for _,j in ipairs(db.designs[m.design].blueprint.joints) do
  if j.kind~="fixed" then joints[#joints+1]=j.id;jnames[#jnames+1]=esc(j.id.." ("..j.kind..")");if j.id==joint then ji=#joints end end
 end end
 if #labels==0 then labels[1]="No nearby bodies" end
 if #jnames==0 then jnames[1]="No moving joints" end
 local names={};for i,g in ipairs(gallery) do names[i]=esc(g.label) end
 local form="lab_fleet:"..session..":"..(seq+1);log("fleet_open",{})
 gallery_forms[name]={form=form,selected=selected,machine=machine,revision=m and m.revision,ids=ids,joints=joints,joint=joints[ji]}
 local fs="formspec_version[4]size[15,11.5]label[.5,.4;Fleet gallery | Showcase composites]"..
 "dropdown[.5,1.3;8,.8;vehicle;"..table.concat(names,",")..";"..selected..";true]"..
 "textarea[.5,2.3;14,1.3;;Design;"..esc(gallery[selected].detail).."]"..
 "button[.5,3.8;5,.8;launch;Build and deploy ahead]label[5.8,4.05;Face clear flat ground first]"..
 "dropdown[.5,5.1;8,.8;body;"..table.concat(labels,",")..";"..idx..";true]"..
 "button[.5,6.1;3,.8;forward;Forward]button[3.7,6.1;3,.8;back;Back]button[6.9,6.1;3,.8;left;Left]button[10.1,6.1;3,.8;right;Right]"..
 "dropdown[.5,7.4;7,.8;joint;"..table.concat(jnames,",")..";"..ji..";true]"..
 "button[7.8,7.4;2.1,.8;minus;Joint -]button[10.1,7.4;2.1,.8;zero;Centre]button[12.4,7.4;2.1,.8;plus;Joint +]"..
 "textarea[.5,8.6;14,1.3;;Status;"..esc(message or "Select a vehicle, deploy, then operate a nearby body. All motion is kinematic.").."]"..
 "button[.5,10.3;3.1,.8;advanced;Advanced]button[3.8,10.3;3.1,.8;desktop;Desktop]button[7.1,10.3;3.1,.8;refresh;Refresh]button_exit[11.2,10.3;3.3,.8;close;Close]"
 mt.show_formspec(name,form,fs)
end
lab_desktop.register("fleet","Fleet gallery","Build and operate showcase vehicles without entering IDs.",function(name) gallery_show(name);return true end)
mt.register_chatcommand("fleet",{description="Build and operate the showcase fleet",func=function(name)
 if not allowed(name) then return false,"Local singleplayer only." end
 gallery_show(name);return true
end})
mt.register_on_player_receive_fields(function(player,form,f)
 if form:sub(1,#"lab_fleet:")~="lab_fleet:" then return false end
 local name=player:get_player_name();local a=gallery_forms[name]
 if not allowed(name) or not a or a.form~=form then return true end
 gallery_forms[name]=nil
 if f.quit then return true end
 local selected=tonumber(f.vehicle) or a.selected
 if selected%1~=0 or not gallery[selected] then selected=a.selected end
 local machine=a.ids[tonumber(f.body) or 0] or a.machine
 local joint=a.joints[tonumber(f.joint) or 0] or a.joint
 if f.desktop then mt.close_formspec(name,form);lab_desktop.open(name);return true end
 if f.advanced then mt.close_formspec(name,form);show(name,machine and db.machines[machine] and db.machines[machine].design,machine);return true end
 local message
 if f.launch then
  local d,why=lab_machines.guided_create(name,gallery[selected].id,"none")
  if d then
   local id,err=lab_machines.guided_deploy(name,d);message=err
   if id then
    mt.close_formspec(name,form);mt.chat_send_player(name,"Deployed "..gallery[selected].label.." ("..id.."). /fleet to operate; /cognition for experiments.");return true
   end
  else message=why end
 elseif f.forward or f.back or f.left or f.right or f.minus or f.zero or f.plus then
  if machine~=a.machine or joint~=a.joint then message="Selection changed; press the action again."
  elseif pilots[name] then message="Release /pilot off before using gallery controls."
  elseif not machine or not db.machines[machine] then message="Select a nearby machine."
  else
   local action=f.forward and "forward" or f.back and "back" or f.left and "left" or f.right and "right" or "joint"
   local amount
   if action=="joint" and joint then amount=f.zero and 0 or math.max(-1,math.min(1,(db.machines[machine].controls[joint] or 0)+(f.plus and .25 or -.25))) end
   local ok,why=operate(name,machine,a.revision,action,joint,amount);message=ok and "Motion applied." or why
  end
 end
 gallery_show(name,selected,machine,joint,message);return true
end)
mt.register_on_leaveplayer(function(p) gallery_forms[p:get_player_name()]=nil end)


-- LAB-017: a physical headquarters and two local survey workers. No remote
-- controller is impersonated; external actors need a separate future grant.
local mission=dofile(mt.get_modpath(mt.get_current_modname()).."/mission.lua")(drive)
local fieldwork=dofile(mt.get_modpath(mt.get_current_modname()).."/fieldwork.lua")(drive)
local fielddb=fieldwork.empty()
local field_ready=true
local field_raw=storage:get_string("hq_field_reports_v1")
if field_raw~="" then
 local ok,v=pcall(mt.parse_json,field_raw)
 local clean=ok and fieldwork.validate(v)
 if clean then fielddb=clean else field_ready=false end
end
local function field_save(report)
 if not field_ready then return nil,"archive_unavailable" end
 local q,why=fieldwork.append(fielddb,report)
 if not q then return nil,why end
 local ok,encoded=pcall(mt.write_json,q)
 if not ok or type(encoded)~="string" or encoded=="" then return nil,"serialization_failed" end
 local saved=pcall(storage.set_string,storage,"hq_field_reports_v1",encoded)
 if not saved or storage:get_string("hq_field_reports_v1")~=encoded then field_ready=false;return nil,"storage_uncertain" end
 fielddb=q;return true
end
local headquarters={}
local hq_forms={}
local archive_forms={}
local hq_show
local fleet_specs={
 {role="headquarters",title="HQ Landship",preset="landship",x=0,z=6.5},
 {role="alpha",title="HQ Scout Alpha",preset="skiff",x=-4.8,z=5},
 {role="beta",title="HQ Scout Beta",preset="skiff",x=4.8,z=5}
}
local function hq_log(event,d)
 seq=seq+1;d=d or {};d.stage="HEADQUARTERS";d.build="LAB-021";d.session=session;d.seq=seq;d.event=event
 mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
end
local function hq_near(name,id)
 local o=lab_machines.observe(name,id)
 if not o then return nil end
 local player=mt.get_player_by_name(name)
 if vector.distance(player:get_pos(),o.position)>12 then return nil end
 return o
end
local function hq_make(name)
 if not allowed(name) or not ready or pilots[name] then return nil,"Release pilot and use a valid local world." end
 if headquarters[name] and headquarters[name].active then return nil,"Stop the current missions first." end
 if count(db.machines)>1 then return nil,"Three free machine slots needed. Pack old machines via /machines." end
 for _,m in pairs(db.machines) do
  local title=db.designs[m.design].title
  for _,spec in ipairs(fleet_specs) do if title==spec.title then return nil,"An HQ body already exists. Reconnect or pack the old fleet." end end
 end
 local player=mt.get_player_by_name(name);local p=player:get_pos();local look=player:get_look_dir()
 local h=math.sqrt(look.x*look.x+look.z*look.z)
 if h<.15 then return nil,"Look horizontally over clear flat ground." end
 local bearing=drive.observe({x=0,y=0,z=0},0,{x=look.x,y=0,z=look.z}).bearing
 local yaw=drive.wrap(math.floor(bearing/(math.pi/2)+.5)*(math.pi/2))
 local c,k=math.cos(yaw),math.sin(yaw)
 local nextdb=copy(db);local ids,placed={},{}

 -- Stage all three records and validate every pose against existing and staged
 -- bodies before one storage commit. No fixture modifies terrain.
 for _,spec in ipairs(fleet_specs) do
  local b,why=model.preset(spec.preset);if not b then return nil,why end
  local design
  for id,d in pairs(nextdb.designs) do if d.title==spec.title then design=id;break end end
  if not design then
   if count(nextdb.designs)>=16 then return nil,"Design library full." end
   design="d"..nextdb.next_id;nextdb.next_id=nextdb.next_id+1
   nextdb.designs[design]={title=spec.title,blueprint=b}
  end
  b=nextdb.designs[design].blueprint
  local zero=model.pose(b,{x=0,y=0,z=0},yaw,{})
  if not zero then return nil,"Invalid formation design." end
  local floor=envelope(zero).min.y
  local m={design=design,position={x=p.x+spec.x*c-spec.z*k,y=p.y+.15-floor,z=p.z+spec.x*k+spec.z*c},yaw=yaw,controls={},revision=0}
  local poses=model.pose(b,m.position,yaw,{})
  local ok,err=clear_space(name,poses)
  if not ok then return nil,spec.title..": "..tostring(err)..". Move to a larger clear flat area." end
  local bounds=envelope(poses)
  for _,a in ipairs(placed) do if overlaps(a,bounds) then return nil,"Formation overlaps; not deployed." end end
  placed[#placed+1]=bounds
  local id="m"..nextdb.next_id;nextdb.next_id=nextdb.next_id+1
  nextdb.machines[id]=m;ids[spec.role]=id
 end
 local ok,why=commit(nextdb)
 if not ok then return nil,why end
 local rendered=0
 for _,id in pairs(ids) do if project(id) then rendered=rendered+1 end end
 lab.revoke(name,"formation changed")
 headquarters[name]={ids=ids,tasks={},active=false,round=0,notice="Fleet saved; "..rendered.."/3 projections created."}
 hq_log("fleet_created",{headquarters=ids.headquarters,alpha=ids.alpha,beta=ids.beta,projected=rendered})
 return true
end
local function hq_reconnect(name)
 if not allowed(name) or not ready then return nil,"Unavailable." end
 if headquarters[name] and headquarters[name].active then return nil,"Stop current missions first." end
 local ids={}
 for id,m in pairs(db.machines) do
  for _,spec in ipairs(fleet_specs) do
   if db.designs[m.design].title==spec.title then
    if ids[spec.role] then return nil,"Ambiguous saved fleet." end
    ids[spec.role]=id
   end
  end
 end
 for _,spec in ipairs(fleet_specs) do if not ids[spec.role] or not hq_near(name,ids[spec.role]) then return nil,"Bring all three saved HQ bodies within 12 nodes." end end
 lab.revoke(name,"formation changed")
 headquarters[name]={ids=ids,tasks={},active=false,round=0,notice="Saved fleet reconnected. Previous session tasks are not resumed."}
 return true
end
local function terrain_samples(name,t)
 local o=hq_near(name,t.body)
 local m=db.machines[t.body]
 if not o or not m or o.revision~=t.last.revision then return {} end
 local poses=pose(m);if not poses then return {} end
 local floor=envelope(poses).min.y
 -- Read the five cells just below the machine envelope; unknown/protected
 -- cells are explicitly marked unavailable, not inferred from appearance.
 local p=vector.round(o.position);p.y=math.floor(floor-.5+1e-6)
 local out={}
 for _,offset in ipairs({{0,0},{-1,0},{1,0},{0,-1},{0,1}}) do
  local q={x=p.x+offset[1],y=p.y,z=p.z+offset[2]}
  local node=not mt.is_protected(q,name) and mt.get_node_or_nil(q)
  local label=node and node.name~="ignore" and node.name or "unavailable"
  out[#out+1]={position=q,node=label}
 end
 return out
end
local function hq_result(name,h,i,status,reason)
 local t=h.tasks[i]
 h.tasks[i]=mission.finish(t,status,reason)
 local last=t.last
 local samples=status=="complete" and terrain_samples(name,t) or {}
 local record={id=t.id,hq=h.ids.headquarters,body=t.body,offer=t.offer,status=status,reason=reason,steps=t.steps,revision=last.revision,position=last.position,yaw=last.yaw,goal=t.goal,bid=t.bid,samples=samples}
 local saved,why=field_save(record)
 h.tasks[i].archived=saved==true
 h.tasks[i].archive_error=why
 h.tasks[i].samples=samples
 hq_log("task_result",{id=t.id,body=t.body,controller=t.controller,status=status,reason=reason,steps=t.steps,revision=last.revision,position=last.position,yaw=last.yaw,goal=t.goal,offer=t.offer,bid=t.bid,samples=samples,archived=saved==true,archive_error=why})
end
local function hq_stop(name,reason)
 lab.revoke(name,reason)
 local h=headquarters[name]
 if not h or not h.active then return end
 h.active=false
 for i,t in ipairs(h.tasks) do if t.status=="assigned" then hq_result(name,h,i,"cancelled",reason) end end
 h.notice="Missions stopped: "..reason
end
local function hq_start(name)
 local h=headquarters[name]
 if not h or h.active or pilots[name] then return nil,"Deploy/reconnect fleet; release pilot and stop any running mission." end
 local base=hq_near(name,h.ids.headquarters)
 if not base then return nil,"Approach the headquarters." end
 if not field_ready then return nil,"Report archive unavailable; preserve stored data before running new missions." end
 local workers,offers,tasks={},{},{}
 for i,role in ipairs({"alpha","beta"}) do
  local o=hq_near(name,h.ids[role]);if not o then return nil,"Bring both scouts nearby." end
  workers[i]=o
  local distance=i==1 and 1.5 or 2
  offers[i]={id="survey-"..role,goal={x=o.position.x-distance*math.sin(o.yaw),y=o.position.y,z=o.position.z+distance*math.cos(o.yaw)}}
 end
 local matching,why=fieldwork.allocate(workers,offers)
 if not matching then return nil,why end
 for _,a in ipairs(matching) do
  local offer=offers[a.offer]
  local t,err=mission.new(session.."-"..(seq+1).."-"..offer.id,workers[a.worker],offer.goal)
  if not t then return nil,err end
  t.offer=offer.id;t.bid=a.cost;tasks[#tasks+1]=t
 end
 lab.revoke(name,"survey dispatched")
 h.tasks=tasks;h.active=true;h.round=h.round+1;h.head_revision=base.revision;h.deadline=mt.get_us_time()+45000000;h.cursor=0
 h.notice="Two offers matched by estimated action cost. Local reference controllers only."
 hq_log("dispatch",{headquarters=h.ids.headquarters,tasks=#tasks,controller="local-reference",matching=matching})
 return true
end
local hq_elapsed=0
mt.register_globalstep(function(dt)
 hq_elapsed=hq_elapsed+dt;if hq_elapsed<.5 then return end;hq_elapsed=0
 for name,h in pairs(headquarters) do if h.active then
  local base=hq_near(name,h.ids.headquarters)
  if not allowed(name) or not ready or not field_ready or not base or base.revision~=h.head_revision or pilots[name] or mt.get_us_time()>=h.deadline then
   hq_stop(name,"headquarters unavailable, changed, pilot active or deadline expired")
  else
   -- Round-robin, at most one proposed movement per half-second across fleet.
   h.cursor=h.cursor%#h.tasks+1
   local i=h.cursor;local t=h.tasks[i]
   if t.status=="assigned" then
    local before=hq_near(name,t.body)
    local action,why=mission.propose(t,before)
    if action=="stop" then hq_result(name,h,i,"complete","target_reached")
    elseif not action then hq_result(name,h,i,"failed",tostring(why))
    else
     hq_log("action_proposed",{id=t.id,body=t.body,revision=t.revision,action=action})
     local ok,err=lab_machines.guided_step(name,t.body,t.revision,action)
     if not ok then hq_result(name,h,i,"failed",tostring(err))
     else
      local after=lab_machines.observe(name,t.body)
      local confirmed,e=mission.confirm(t,before,after,action)
      if not confirmed then hq_result(name,h,i,"failed",tostring(e))
      else h.tasks[i]=confirmed;hq_log("action_observed",{id=t.id,body=t.body,action=action,revision=after.revision,position=after.position,yaw=after.yaw}) end
     end
    end
   end
   local any=false;for _,t in ipairs(h.tasks) do if t.status=="assigned" then any=true end end
   if not any then h.active=false;h.notice="All assignments terminal. Inspect outcomes; failed tasks are not successes.";hq_log("dispatch_end",{headquarters=h.ids.headquarters}) end
  end
 end end
end)
function lab_machines.hq_snapshot(name)
 if not allowed(name) or not ready then return {schema="slf.hq_report/1",available=false} end
 local h=headquarters[name]
 if not h or not hq_near(name,h.ids.headquarters) then return {schema="slf.hq_report/1",available=false} end
 return {schema="slf.hq_report/1",available=true,headquarters=h.ids.headquarters,active=h.active,round=h.round,bodies=copy(h.ids),tasks=copy(h.tasks),scope="local_kinematic_observation"}
end
luanti_ide.register_capability("fleet.hq_status",{description="Read the nearby headquarters' local mission report.",input={},mode="read"},function(_,context)
 return lab_machines.hq_snapshot(context and context.player or "")
end)
function lab_machines.hq_archive(name)
 if not allowed(name) or not ready or not field_ready then return {schema="slf.hq_archive/1",available=false,reason="unavailable"} end
 local h=headquarters[name]
 if not h or not hq_near(name,h.ids.headquarters) then return {schema="slf.hq_archive/1",available=false,reason="approach_and_reconnect"} end
 local report,why=fieldwork.recent(fielddb,h.ids.headquarters)
 if not report then return {schema="slf.hq_archive/1",available=false,reason=why} end
 report.available=true;return report
end
luanti_ide.register_capability("fleet.hq_archive",{description="Read retained reports and sampled terrain for the connected nearby HQ.",input={},mode="read"},function(_,context)
 return lab_machines.hq_archive(context and context.player or "")
end)
-- Explicit user publication only. No auto-poll, remote actuator or new authority.
local function hq_publish(name)
 if not allowed(name) then return false,"Local only." end
 local snapshot=lab_machines.hq_archive(name)
 if not snapshot.available then return false,"Approach and reconnect a saved HQ first." end
 local ok,data=pcall(mt.write_json,{report=snapshot})
 if not ok or type(data)~="string" or #data>16384 then return false,"Snapshot serialization or size limit." end
 local sent,why=luanti_ide.request_capability(name,"invoke","fleet.report_publish",data,function(status,result)
  local confirmed=status=="ok" and type(result)=="table" and type(result.sequence)=="number" and result.sequence>=1 and result.sequence%1==0 and type(result.sha256)=="string" and #result.sha256==64 and result.sha256:match("^[0-9a-f]+$")
  hq_log("report_publish",{status=confirmed and "confirmed" or status,headquarters=snapshot.headquarters,sequence=confirmed and result.sequence or nil,sha256=confirmed and result.sha256 or nil})
  if mt.get_player_by_name(name) then
   mt.chat_send_player(name,confirmed and ("HQ snapshot published. Host sequence "..result.sequence..".") or ("HQ publication not confirmed: "..tostring(status)..". Check the host before retrying."))
  end
 end)
 if not sent then return false,tostring(why) end
 return true,"Publishing a snapshot to the configured loopback bridge; wait for confirmation in chat."
end
mt.register_chatcommand("hqpublish",{description="Explicitly publish the connected HQ archive to the optional local host",func=hq_publish})
local function archive_show(name)
 if not allowed(name) then return end
 local v=lab_machines.hq_archive(name)
 local lines={}
 if not v.available then lines[1]="Archive unavailable: "..tostring(v.reason)
 else
  lines[1]=string.format("Retained %d | complete %d | failed %d | cancelled %d | evicted worldwide %d",v.retained,v.complete,v.failed,v.cancelled,v.evicted_worldwide)
  for _,r in ipairs(v.reports) do
   lines[#lines+1]=string.format("%s | %s | %s | %d actions | estimated %d",r.body,r.offer,r.status,r.steps,r.bid)
   lines[#lines+1]="  "..r.reason.." @ "..mt.pos_to_string(vector.round(r.position))
   local nodes={};for _,sample in ipairs(r.samples) do nodes[#nodes+1]=sample.node end
   if #nodes>0 then lines[#lines+1]="  Below body: "..table.concat(nodes,", ") end
  end
 end
 local f="lab_hq_archive:"..session..":"..(seq+1);hq_log("archive_open",{});archive_forms[name]=f
 mt.show_formspec(name,f,"formspec_version[4]size[15,11]label[.5,.4;Field archive | Retained mission evidence]"..
 "textarea[.5,1.2;14,7.9;;Latest eight reports for this headquarters;"..esc(table.concat(lines,"\n")).."]"..
 "label[.5,9.45;Last 64 terminal reports per world. No active task is restored.]"..
 "button[.5,10.25;3.5,.65;hq;Headquarters]button[4.3,10.25;2.6,.65;refresh;Refresh]button[7.1,10.25;3.8,.65;publish;Publish to local host]button_exit[11.2,10.25;3.3,.65;close;Close]")
end
mt.register_chatcommand("hqarchive",{description="Inspect the connected headquarters field archive",func=function(name) if not allowed(name) then return false,"Local only." end;archive_show(name);return true end})
lab_desktop.register("hq_archive","Field archive","Inspect retained terminal reports from the nearby connected headquarters.",function(name) archive_show(name);return true end)
mt.register_on_player_receive_fields(function(player,form,f)
 if form:sub(1,#"lab_hq_archive:")~="lab_hq_archive:" then return false end
 local name=player:get_player_name()
 if not allowed(name) or archive_forms[name]~=form then return true end
 archive_forms[name]=nil
 if f.quit then return true end
 if f.hq then mt.close_formspec(name,form);hq_show(name)
 elseif f.publish then
  local _,message=hq_publish(name);mt.chat_send_player(name,message);archive_show(name)
 elseif f.refresh then archive_show(name) end
 return true
end)
hq_show=function(name,message)
 if not allowed(name) then return end
 local h=headquarters[name];local lines={}
 if h then
  for _,spec in ipairs(fleet_specs) do
   local id=h.ids[spec.role];local o=hq_near(name,id)
   lines[#lines+1]=spec.title.." | "..tostring(id).." | "..(o and mt.pos_to_string(vector.round(o.position)) or "out of range / missing")
  end
  for _,t in ipairs(h.tasks) do
   local o=drive.observe(t.last.position,t.last.yaw,t.goal)
   lines[#lines+1]=string.format("%s | %s | %s | %d moves | remaining %.2f | %s",t.body,t.offer,t.status,t.steps,o.distance,t.archive_error and ("archive: "..t.archive_error) or t.reason or t.controller)
  end
 else lines[1]="No headquarters linked this session. Deploy a new fleet or reconnect saved HQ bodies." end
 local f="lab_hq:"..session..":"..(seq+1);hq_log("form_open",{});hq_forms[name]=f
 local fs="formspec_version[4]size[15,11]label[.5,.4;LANDSHIP HQ | Distributed field operations]"..
 "textarea[.5,1.2;14,1.6;;Formation;Landship and two survey skiffs. Stand in a large clear flat area and look horizontally. Deployment uses three machine slots.]"..
 "button[.5,3;4.5,.8;deploy;Deploy headquarters fleet]button[5.3,3;4,.8;reconnect;Reconnect saved fleet]"..
 "button[.5,4;4.5,.8;dispatch;Allocate survey offers]button[5.3,4;3.2,.8;stop;Stop missions]button[9,4;3,.8;refresh;Refresh]"..
 "textarea[.5,5.1;14,3.5;;Fleet roster and survey reports;"..esc(table.concat(lines,"\n")).."]"..
 "label[.5,8.85;"..esc(h and h.active and "RUNNING | /hqstop cancels" or lab.running(name) and "LAB RUNNING | /hqstop cancels" or "IDLE | Open Research lab for resident control").."]"..
 "textarea[.5,9.2;14,1.05;;Status;"..esc(message or (h and h.notice) or "Deploy or reconnect, then open Research lab to bind a controller.").."]"..
 "button[.5,10.25;3,.65;desktop;Desktop]button[3.8,10.25;3.5,.65;archive;Field archive]button[7.5,10.25;3.5,.65;research;Research lab]button_exit[11.2,10.25;3.3,.65;close;Close]"
 mt.show_formspec(name,f,fs)
end
lab_machines.open_hq=function(name) hq_show(name);return true end
lab_desktop.register("headquarters","Landship headquarters","Deploy a three-body fleet and dispatch local survey missions.",lab_machines.open_hq)
mt.register_chatcommand("hq",{description="Open mobile headquarters",func=function(name) if not allowed(name) then return false,"Local singleplayer only." end;return lab_machines.open_hq(name) end})
mt.register_chatcommand("hqstop",{description="Cancel headquarters missions and release resident control",func=function(name) hq_stop(name,"operator");return true,"HQ missions stopped and resident released." end})
mt.register_on_player_receive_fields(function(player,form,f)
 if form:sub(1,#"lab_hq:")~="lab_hq:" then return false end
 local name=player:get_player_name()
 if not allowed(name) or hq_forms[name]~=form then return true end
 hq_forms[name]=nil
 if f.quit then return true end
 if f.desktop then mt.close_formspec(name,form);lab_desktop.open(name);return true end
 if f.research then mt.close_formspec(name,form);lab.open(name);return true end
 if f.archive then mt.close_formspec(name,form);archive_show(name);return true end
 local ok,why
 if f.deploy then
  ok,why=hq_make(name)
  if ok then mt.close_formspec(name,form);mt.chat_send_player(name,headquarters[name].notice.." Right-click landship or /hq.");return true end
 elseif f.reconnect then ok,why=hq_reconnect(name)
 elseif f.dispatch then
  ok,why=hq_start(name)
  if ok then mt.close_formspec(name,form);mt.chat_send_player(name,"Scouts dispatched. Watch them move; /hq for results, /hqstop to cancel.");return true end
 elseif f.stop then hq_stop(name,"operator") end
 hq_show(name,why);return true
end)
mt.register_on_leaveplayer(function(p)
 local name=p:get_player_name();hq_stop(name,"player left");headquarters[name]=nil;hq_forms[name]=nil;archive_forms[name]=nil
end)
mt.register_on_mods_loaded(function()
 local p,n=0,0
 for k,v in pairs(mission.selftest()) do n=n+1;if v==true then p=p+1 end;hq_log("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 hq_log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)


mt.register_on_mods_loaded(function()
 local checks=fieldwork.selftest()
 local encoded=mt.write_json(fieldwork.empty())
 checks.engine_empty_json=type(encoded)=="string" and fieldwork.validate(mt.parse_json(encoded))~=nil
 checks.saved_archive_valid=field_ready
 local p,n=0,0
 local function report(event,d)
  seq=seq+1;d.stage="FIELDWORK";d.build="LAB-021";d.session=session;d.seq=seq;d.event=event
  mt.log("action","[IDE-LAB] "..mt.write_json(d));if lab_diagnostics then lab_diagnostics.record(d) end
 end
 for k,v in pairs(checks) do n=n+1;if v==true then p=p+1 end;report("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
 report("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)

lab=dofile(path.."/laboratory.lua")({
    drive=drive,model=model,recipe=recipe,contract=dofile(path.."/inhabit.lua")(drive),
    session=session,storage=storage,allowed=allowed,near=hq_near,save=reuse_design,
    available=function(name)
        local h=headquarters[name]
        if not h or h.active or pilots[name] then return nil end
        return hq_near(name,h.ids.headquarters),h.ids
    end
})
