-- Logical machine records are authoritative; temporary entities are views.
local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local storage=mt.get_mod_storage()
local db={version=1,next_id=1,designs={},machines={}}
local ready=true
local forms,views={},{}
local esc=mt.formspec_escape
local session=tostring(os.time()).."-"..mt.get_us_time()
local seq=0
local function log(event,d)
    seq=seq+1;d=d or {};d.stage="MACHINES";d.build="LAB-009";d.session=session;d.seq=seq;d.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(d))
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
    return model.pose_validated(db.designs[m.design].blueprint,m.position,m.yaw,m.controls)
end
local box, overlaps = model.bounds, model.overlaps
local function envelope(poses)
    local a={min={x=math.huge,y=math.huge,z=math.huge},max={x=-math.huge,y=-math.huge,z=-math.huge}}
    for _,p in pairs(poses) do local b=box(p);for _,k in ipairs({"x","y","z"}) do a.min[k]=math.min(a.min[k],b.min[k]);a.max[k]=math.max(a.max[k],b.max[k]) end end
    return a
end
local deploy_body, body_overlap
local function workshop_overlap(boxes)
    for _, m in pairs(db.machines) do
        local p = pose(m)
        if p then
            local area = envelope(p)
            for _, candidate in pairs(boxes) do
                if overlaps(area, candidate) then return true end
            end
        end
    end
    return false
end
local function clear_space(name,poses,exclude)
    if not poses then return nil,"invalid_pose" end
    local a=envelope(poses)
    if body_overlap and body_overlap(a) then return nil,"another_composite" end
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
        if allowed(name) and m and views[self.machine] and views[self.machine][self.part]==self.object and vector.distance(player:get_pos(),self.object:get_pos())<=8 then show(name,m.design,self.machine,"Machine selected.") end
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
    if action=="forward" or action=="back" then
        local d=action=="forward" and .5 or -.5
        target.position.x=target.position.x-math.sin(target.yaw)*d;target.position.z=target.position.z+math.cos(target.yaw)*d
    elseif action=="left" or action=="right" then target.yaw=target.yaw+(action=="left" and -.15 or .15)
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
show=function(name,design,id,message,project_id)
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
    local form="lab_machines:"..session..":"..(seq+1);log("form_open",{});forms[name]={form=form,design=design,id=id,revision=m and m.revision,project=project_id}
    local fs="formspec_version[4]size[17,12.8]label[0.4,0.35;Machine workshop | Create - Compose - Deploy - Operate]"..
        "textarea[0.4,1;7.8,3.2;;Saved designs and machines;"..esc(lines()).."]"..
        "textarea[8.5,1;8.1,3.2;;Parts / anchors / live joints;"..esc(table.concat(details,"\n")).."]"..
        "dropdown[0.4,4.5;3.2,0.8;preset;rover,mech,crane;1]button[3.8,4.5;3.6,0.8;new;New design]"..
        "field[7.7,4.5;5.3,0.8;draft;Constructor draft key;project-p1]button[13.3,4.5;3.3,0.8;import;Import draft]"..
        "field[0.4,5.65;2.4,0.8;design;Design ID;"..esc(design or "").."]field[3,5.65;2.4,0.8;addon;Addon design;]field[5.6,5.65;3.2,0.8;parent;Parent part;core]"..
        "field[9,5.65;2.4,0.8;anchor;Anchor;rear_mount]field[11.6,5.65;2.4,0.8;child_anchor;Addon anchor;bottom]field[14.2,5.65;2.4,0.8;prefix;Prefix;addon]"..
        "button[0.4,6.55;3.6,0.8;select;Select IDs]button[4.2,6.55;4.4,0.8;compose;Compose new design]button[8.8,6.55;3.5,0.8;deploy;Deploy ahead]"..
        (deploy_body and "button[12.5,6.55;4.1,0.8;embody;Deploy for controller]" or "")..
        "field[0.4,7.75;2.7,0.8;machine;Machine ID;"..esc(id or "").."]button[3.3,7.75;2.3,0.8;forward;Forward]button[5.8,7.75;2.3,0.8;back;Back]"..
        "button[8.3,7.75;2.3,0.8;left;Turn left]button[10.8,7.75;2.3,0.8;right;Turn right]button[13.3,7.75;3.3,0.8;pack;Pack machine]"..
        "field[0.4,8.85;4.7,0.8;joint;Moving joint ID;turret]field[5.3,8.85;3.6,0.8;amount;Motion -1 to 1;0.5]button[9.1,8.85;3.5,0.8;actuate;Move joint]"..
        "textarea[0.4,9.85;16.2,1.35;;Guidance;"..esc(message or (ready and "New design creates a reusable template. Compose keeps originals. Deploy in clear space; Select IDs or right-click a machine. Pack removes the instance, not the design. Kinematic motion only." or "Storage unavailable; no mutation permitted.")).."]"..
        "button[0.4,11.65;3,0.8;confirm;Confirm UI]button[3.6,11.65;3,0.8;desktop;Desktop]button_exit[13.6,11.65;3,0.8;close;Close]"
    mt.show_formspec(name,form,fs)
end
lab_machines = {
    open = function(name, context)
        show(name, nil, nil, nil, context and context.project)
        return true
    end,
    design = function(id)
        local design = db.designs[id]
        return design and copy(design)
    end,
    overlaps = workshop_overlap,
    register_embodiment = function(deployer, overlap)
        assert(not deploy_body and type(deployer) == "function" and type(overlap) == "function")
        deploy_body, body_overlap = deployer, overlap
    end,
}
lab_desktop.register("machines","Machine workshop","Design, compose, deploy and operate persistent kinematic machines.",lab_machines.open)
mt.register_chatcommand("machines",{description="Open the machine workshop",func=function(name) if not allowed(name) then return false,"Local singleplayer only." end;show(name);return true end})
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,13)~="lab_machines:" then return false end
    local name=player:get_player_name();local a=forms[name]
    if not allowed(name) or not a or a.form~=form then return true end
    forms[name]=nil
    if f.quit then return true end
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
            local combined,why=model.compose(b.blueprint,c.blueprint,f.parent,f.anchor,f.child_anchor,f.prefix);local k
            if combined then k,why=add_design(combined,"Composite "..f.design.." + "..f.addon) end
            design=k or design;message=k and ("New composite "..k.."; originals retained.") or why
        end
    elseif f.embody and deploy_body then
        if db.designs[f.design] then
            mt.close_formspec(name,form)
            deploy_body(name,{design=f.design,project=a.project})
            return true
        end
        message="Enter a saved design ID."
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
    show(name,design,id,message,a.project);return true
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
