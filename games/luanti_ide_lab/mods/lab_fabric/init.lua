-- Integrated local lab. World blocks are views of a persistent logical graph.
local mt=minetest
local path=mt.get_modpath(mt.get_current_modname())
local fabric=dofile(path.."/fabric.lua")
local assembly=dofile(path.."/assembly.lua")
local reg=fabric.registry()
local graph=fabric.new(reg)
local storage=mt.get_mod_storage()
local session=tostring(os.time()).."-"..tostring(mt.get_us_time())
local sequences={}
local active={}
local selected={}
local running=false
local elapsed=0
local positions={}
local next_id=1
local ready=true
local confirmed=false
local last="Build a graph, select an output, then connect it to another block's input."
local function log(stage,event,data)
    sequences[stage]=(sequences[stage] or 0)+1;data=data or {}
    data.build,data.stage,data.session,data.seq,data.event="LAB-003",stage,session,sequences[stage],event
    mt.log("action","[IDE-LAB] "..mt.write_json(data))
    if lab_diagnostics then lab_diagnostics.record(data) end
end
local raw=storage:get_string("workspace")
local previous_digest=storage:get_string("shutdown_digest")
local previous_session=storage:get_string("shutdown_session")
local digest_match=nil
if raw~="" and previous_digest~="" and previous_session~="" and previous_session~=session and mt.sha1 then
    digest_match=mt.sha1(raw)==previous_digest
    log("FABRIC","restart_digest",{status=digest_match and "PASS" or "FAIL",previous_session=previous_session})
end
if raw~="" then
    local ok,s=pcall(mt.parse_json,raw)
    if not ok or type(s)~="table" or not graph.restore(s.graph) or (s.positions~=nil and type(s.positions)~="table") or type(s.next_id)~="number" or s.next_id%1~=0 or s.next_id<1 or s.next_id>1000000000 then
        ready=false;last="Stored workspace could not be read. Preserved without changes; send the log."
        log("FABRIC","restore_failed",{})
    else positions=s.positions or {};next_id=s.next_id;log("FABRIC","restored",{tick=graph.snapshot().tick,revision=graph.snapshot().revision}) end
end
local function save()
    if not ready then return false end
    if not next(graph.snapshot().nodes) and raw=="" then return true end
    local encoded=mt.write_json({graph=graph.snapshot(),positions=positions,next_id=next_id})
    if not encoded then running=false;last="Serialization failed; send the log.";return false end
    storage:set_string("workspace",encoded);return true
end
local function player_ok(name)
    return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil
end
local colors={source="#D9AE48",scale="#5077C8",memory="#3B9C77",increment="#AB76C4",positive="#B86252"}
local kinds={"source","scale","memory","increment","positive"}
local function valid_position(p)
    if type(p)~="table" then return false end
    for _,k in ipairs({"x","y","z"}) do if type(p[k])~="number" or p[k]%1~=0 or math.abs(p[k])>30900 then return false end end
    return true
end
-- A restored logical graph must retain a one-to-one spatial binding.
if raw~="" and ready then
    local snapshot=graph.snapshot();local occupied={}
    for id,n in pairs(snapshot.nodes) do
        local p=positions[id]
        if not valid_position(p) or occupied[mt.pos_to_string(p)] then ready=false;break end
        occupied[mt.pos_to_string(p)]=true
    end
    for id in pairs(positions) do if not snapshot.nodes[id] then ready=false end end
    if not ready then last="Workspace bindings invalid. Saved data preserved; send debug.txt.";log("FABRIC","binding_restore_failed",{}) end
end
local function located(id,name)
    local p=positions[id];local player=mt.get_player_by_name(name)
    if not player or not valid_position(p) or vector.distance(player:get_pos(),p)>8 or mt.is_protected(p,name) then return false end
    local node=mt.get_node_or_nil(p)
    return node and node.name=="lab_fabric:"..tostring((graph.snapshot().nodes[id] or {}).kind) and mt.get_meta(p):get_string("graph_id")==id
end
local function find_air(player)
    local p=vector.round(player:get_pos());local name=player:get_player_name()
    for r=2,5 do
        for _,d in ipairs({{r,0},{0,r},{-r,0},{0,-r},{r,r},{-r,r},{r,-r},{-r,-r}}) do
            local q={x=p.x+d[1],y=p.y+1,z=p.z+d[2]}
            local node=mt.get_node_or_nil(q)
            if node and node.name=="air" and not mt.is_protected(q,name) and vector.distance(p,q)<7 then return q end
        end
    end
end
local function create(player,kind)
    if not ready then return nil,"workspace_unavailable" end
    local p=find_air(player);if not p then return nil,"no_clear_space" end
    local id="n"..next_id;next_id=next_id+1
    local ok,why=graph.add(id,kind);if not ok then return nil,why end
    mt.set_node(p,{name="lab_fabric:"..kind})
    if mt.get_node(p).name~="lab_fabric:"..kind then graph.remove(id);return nil,"placement_failed" end
    local meta=mt.get_meta(p);meta:set_string("graph_id",id)
    meta:set_string("infotext",id.." | "..kind.." - right-click")
    positions[id]=p;save()
    log("FABRIC","node_created",{id=id,kind=kind})
    return id
end
local function step()
    if not ready then return nil,"workspace_unavailable" end
    local ok,why=graph.step()
    if not ok then running=false;last="Paused: "..tostring(why);log("FABRIC","step_rejected",{reason=why});return nil,why end
    if not save() then return nil,"save_failed" end
    return true
end
local function demo(player)
    if next(graph.snapshot().nodes) then return "Workspace already contains objects; nothing overwritten." end
    local a,e=create(player,"source");if not a then return tostring(e) end
    local b,e=create(player,"scale");if not b then return "Partial demo retained: "..tostring(e) end
    local c,e=create(player,"memory");if not c then return "Partial demo retained: "..tostring(e) end
    assert(graph.connect(a,"out",b,"input"));assert(graph.connect(b,"out",c,"input"));save()
    return "Source -> Scale -> Memory. Step three times to see 2 x 3 = 6. Right-click any block."
end
local esc=mt.formspec_escape
local function show(name,id)
    if not player_ok(name) then return end
    local s=graph.snapshot();local lines={}
    for k,n in pairs(s.nodes) do lines[#lines+1]=k.." "..n.kind.." = "..tostring(n.outputs.out) end;table.sort(lines)
    for _,l in ipairs(s.links) do lines[#lines+1]=l.from.."."..l.out.." -> "..l.to.."."..l.input end
    local o=id and s.nodes[id]
    local form="lab_fabric:"..session..":"..((sequences.FABRIC or 0)+1)
    log("FABRIC","form_open",{kind=o and o.kind or "dashboard",id=id})
    active[name]={form=form,id=id,revision=s.revision}
    local fs="formspec_version[4]size[14,11]"..
        "label[0.4,0.35;Spatial IDE Lab | "..(o and esc(id.." / "..o.kind) or "Workspace").."]"..
        "label[0.4,1.0;"..esc("Tick "..s.tick.." | "..(running and "Running" or "Paused").." | Selected output: "..(selected[name] or "none")).."]"..
        "textarea[0.4,1.5;13.1,1.2;;Guidance;"..esc(last).."]"..
        "button[0.4,2.9;2.2,0.8;step;Step]button[2.8,2.9;2.2,0.8;run;Run]button[5.2,2.9;2.2,0.8;pause;Pause]"..
        "button[7.6,2.9;2.5,0.8;refresh;Refresh]button[10.3,2.9;3.2,0.8;confirm;Confirm interface]"..
        "textarea[0.4,4;13.1,2.65;;Graph and signals;"..esc(table.concat(lines,"\n")).."]"
    if o then
        local param=o.kind=="source" and "value" or (o.kind=="scale" and "factor" or nil)
        if param then fs=fs.."field[0.4,7;5.5,0.8;value;"..param..";"..esc(tostring(o.params[param])).."]button[6.1,7;2.5,0.8;apply;Apply]" end
        fs=fs.."button[0.4,8.05;4,0.8;select;Select output]button[4.6,8.05;4.6,0.8;connect;Connect selected here]button[9.4,8.05;4,0.8;disconnect;Disconnect input]"..
            "button[0.4,9.1;3,0.8;dashboard;Workspace]button[3.6,9.1;3,0.8;help;Help / Why]"
    else
        fs=fs.."button[0.4,7;3.1,0.8;demo;Build example]button[3.7,7;3.1,0.8;add_source;Add source]button[7,7;3.1,0.8;add_scale;Add scale]button[10.3,7;3.1,0.8;add_memory;Add memory]"..
            "button[0.4,8;3.1,0.8;add_increment;Add increment]button[3.7,8;3.1,0.8;add_positive;Add positive]button[7,8;3.1,0.8;blueprint;Blueprint]button[10.3,8;3.1,0.8;host;Host IDE]"..
            "button[0.4,9;3.1,0.8;help;Help / Why]"
    end
    fs=fs.."button_exit[10.3,10;3.1,0.8;close;Close]"
    mt.show_formspec(name,form,fs)
end
for _,kind in ipairs(kinds) do
    mt.register_node("lab_fabric:"..kind,{description="Fabric "..kind,tiles={"[fill:16x16:"..colors[kind].."^[fill:8x8:4,4:#293746"},diggable=false,groups={},
        on_rightclick=function(pos,node,player,itemstack)
            if player and player:is_player() then
                local name=player:get_player_name();local id=mt.get_meta(pos):get_string("graph_id")
                if player_ok(name) and located(id,name) then show(name,id) end
            end
            return itemstack
        end})
end
mt.register_chatcommand("lab",{description="Open spatial IDE workspace",func=function(name)
    if not player_ok(name) then return false,"Local singleplayer only." end
    show(name);return true
end})
mt.register_on_player_receive_fields(function(player,form,fields)
    if form:sub(1,11)~="lab_fabric:" then return false end
    local name=player:get_player_name();local a=active[name]
    if not player_ok(name) or not a or a.form~=form then return true end
    active[name]=nil
    if fields.quit then return true end
    local id=a.id;local s=graph.snapshot();local o=id and s.nodes[id]
    if id and not located(id,name) then mt.close_formspec(name,form);return true end
    if fields.confirm then confirmed=true;log("FABRIC","manual_ui_confirmed",{kind=o and o.kind or "dashboard"})
    elseif fields.help then last="Source generates a value. Scale multiplies its input. Memory latches its input. Increment adds one; Positive emits a boolean. Each link delays one tick. Select an output and connect it to another block."
    elseif fields.dashboard then id=nil
    elseif fields.host then
        mt.close_formspec(name,form)
        if luanti_ide and luanti_ide.open_workbench then luanti_ide.open_workbench(name) else mt.chat_send_player(name,"Optional host workbench unavailable.") end
        return true
    elseif fields.blueprint then
        local b=assembly.example();local c=assembly.compile(b);local n=0;for _ in pairs(c.clusters) do n=n+1 end
        last="Blueprint example: core, arm, tip; motor hinge + fixed bolt; "..n.." rigid clusters. Topology only, not simulated physics."
        log("ASSEMBLY","blueprint_inspected",{clusters=n,moving=#c.moving})
    elseif fields.select and o then selected[name]=id;last="Output selected. Right-click a destination and press Connect selected here."
    elseif fields.refresh then last="Refreshed from current state."
    elseif not ready then last="Workspace unavailable; no change applied."
    elseif fields.pause then running=false;last="Paused."
    elseif fields.run then running=true;elapsed=0;last="Running at up to 2 ticks/s. Close the form; computation continues."
    elseif fields.step then running=false;local ok,why=step();last=ok and "One tick completed." or tostring(why)
    elseif fields.demo and not id then last=demo(player)
    elseif not id then
        for _,k in ipairs(kinds) do if fields["add_"..k] then local n,why=create(player,k);last=n and ("Created "..n..". Right-click the new block.") or tostring(why);break end end
    elseif a.revision~=s.revision then last="Graph changed while the form was open. Refreshed; retry the edit."
    elseif fields.apply and o then
        local key=o.kind=="source" and "value" or (o.kind=="scale" and "factor" or nil)
        local value=tonumber(fields.value or "")
        local ok,why=graph.set(id,key,value);if ok then save() end
        last=ok and "Parameter updated. Step or run to propagate." or tostring(why)
    elseif fields.connect and o then
        local source=selected[name]
        if not source or not located(source,name) then last="Select a nearby source output first.";show(name,id);return true end
        local ok,why=graph.connect(source,"out",id,"input");if ok then save() end
        last=ok and "Connected. Step or run to propagate." or tostring(why)
    elseif fields.disconnect and o then local ok,why=graph.disconnect(id,"input");if ok then save() end;last=ok and "Disconnected." or tostring(why) end
    show(name,id);return true
end)
mt.register_on_leaveplayer(function(player) local name=player:get_player_name();active[name]=nil;selected[name]=nil;running=false;save() end)
mt.register_globalstep(function(dt)
    if not running then return end
    elapsed=elapsed+dt
    if elapsed>=0.5 then elapsed=0;step() end
end)
local function report(stage,results)
    local p,f=0,0
    for id,ok in pairs(results) do
        if ok then p=p+1 else f=f+1 end
        log(stage,"auto_check",{id=id,status=ok and "PASS" or "FAIL"})
    end
    log(stage,"auto_summary",{passed=p,failed=f,required=p+f,pending=0,status=f==0 and "PASS" or "FAIL"})
end
local started=false
mt.register_on_joinplayer(function(player)
    if started or not mt.is_singleplayer() then return end
    started=true;local name=player:get_player_name()
    mt.after(8,function()
        if not player_ok(name) then return end
        local ok,results=pcall(fabric.selftest)
        report("FABRIC",ok and results or {selftest_exception=false})
        local good,ar=pcall(assembly.selftest)
        report("ASSEMBLY",good and ar or {selftest_exception=false})
        -- Real engine integration: check JSON roundtrip using the same serializer as save.
        local sample=fabric.new(reg)
        sample.add("a","source");sample.add("m","memory");sample.connect("a","out","m","input")
        sample.step();sample.step()
        local encoded=mt.write_json(sample.snapshot())
        local roundtrip=fabric.new(reg)
        local decoded=encoded and mt.parse_json(encoded)
        local restored=decoded and roundtrip.restore(decoded)
        report("FABRIC_JSON",{roundtrip=restored==true and roundtrip.snapshot().nodes.m.outputs.out==2})
        -- Start the actual interactive demo only for an empty workspace. Never replace user nodes.
        if ready and not next(graph.snapshot().nodes) then
            local player=mt.get_player_by_name(name)
            last=demo(player)
            local snapshot=graph.snapshot()
            if #snapshot.links==2 then
                local a,b,c=step(),step(),step()
                local output
                for _,n in pairs(graph.snapshot().nodes) do if n.kind=="memory" then output=n.outputs.out end end
                report("FABRIC_WORLD",{demo_placed=a==true and b==true and c==true,propagation=output==6})
                last="Example created and stepped: memory = 6. Explore the colored blocks or open /lab."
            else log("FABRIC_WORLD","auto_summary",{status="INCOMPLETE",reason="demo placement incomplete"}) end
        else
            local matched,missing,unloaded=0,0,0
            for id,n in pairs(graph.snapshot().nodes) do
                local p=positions[id]
                if not valid_position(p) then missing=missing+1 else
                    local node=mt.get_node_or_nil(p)
                    if not node or node.name=="ignore" then unloaded=unloaded+1
                    elseif node.name=="lab_fabric:"..n.kind and mt.get_meta(p):get_string("graph_id")==id then matched=matched+1
                    else missing=missing+1 end
                end
            end
            log("FABRIC_WORLD","workspace_existing",{ready=ready,tick=graph.snapshot().tick,matched=matched,missing=missing,unloaded=unloaded,
                status=(not ready or missing>0 or digest_match==false) and "FAIL" or ((unloaded>0 or digest_match==nil) and "INCOMPLETE" or "PASS")})
        end
        mt.chat_send_player(name,"Integrated lab: /lab opens the workspace. Right-click colored blocks to connect and inspect.")
    end)
end)
mt.register_on_shutdown(function()
    running=false
    local saved=save()
    local data=storage:get_string("workspace")
    if saved and ready and data~="" and mt.sha1 then
        storage:set_string("shutdown_digest",mt.sha1(data))
        storage:set_string("shutdown_session",session)
    end
    log("FABRIC","shutdown",{tick=graph.snapshot().tick,revision=graph.snapshot().revision,saved=saved==true,manual_formspec=confirmed and "CONFIRMED" or "PENDING"})
end)

-- Trusted in-world application launcher.
lab_fabric={open=function(name) if not player_ok(name) then return false end;show(name);return true end}
