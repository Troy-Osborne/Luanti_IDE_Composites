local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local state=model.new()
local storage=mt.get_mod_storage()
local ready=true
local raw=storage:get_string("desktop")
if raw~="" then
    local ok,v=pcall(mt.parse_json,raw)
    ready=ok and state.restore(v)==true
end
local session=tostring(os.time()).."-"..mt.get_us_time()
local seq=0
local forms={}
local selections={}
local apps={}
local esc=mt.formspec_escape
local function log(event,data)
    seq=seq+1;data=data or {};data.stage="DESKTOP";data.build="LAB-004+";data.session=session;data.seq=seq;data.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(data))
    if lab_diagnostics then lab_diagnostics.record(data) end
end
local function save()
    if not ready then return false end
    local encoded=mt.write_json(state.snapshot())
    if not encoded then return false end
    storage:set_string("desktop",encoded);return true
end
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function keys(t)
    local a={} for k in pairs(t) do a[#a+1]=k end;table.sort(a);return a
end
local function choose(t,k)
    return t[k] and k or keys(t)[1]
end
local function place(name,project,app,title)
    local player=mt.get_player_by_name(name)
    if not ready or not player or not apps[app] then return nil,"application_unavailable" end
    local p=vector.round(player:get_pos())
    for r=2,5 do for _,d in ipairs({{r,0},{0,r},{-r,0},{0,-r},{r,r},{-r,-r}}) do
        local q={x=p.x+d[1],y=p.y+1,z=p.z+d[2]}
        local n=mt.get_node_or_nil(q)
        if n and n.name=="air" and not mt.is_protected(q,name) then
            local k,why=state.station(project,title,app,q)
            if not k then return nil,why end
            mt.set_node(q,{name="lab_desktop:station"})
            local meta=mt.get_meta(q);meta:set_string("station_id",k);meta:set_string("infotext",title.." | "..app.." - right-click")
            if not save() then log("save_failed",{});return nil,"save_failed" end
            log("station_created",{id=k,app=app});return k
        end
    end end
    return nil,"no_clear_space"
end
local show
local function launch(name,app,context)
    local a=apps[app]
    if not a then return false,"Application not registered; saved station retained." end
    local ok,result=pcall(a.open,name,context or {})
    if not ok or result==false then return false,"Application unavailable." end
    log("app_open",{app=app});return true
end
lab_desktop={
    register=function(id,label,help,open)
        assert(type(id)=="string" and id:match("^[%w_][%w_.%-]*$") and not apps[id] and type(open)=="function")
        apps[id]={label=label,help=help,open=open}
    end,
    open=function(name) show(name) end,
    snapshot=state.snapshot
}
lab_desktop.register("desktop","Desktop","Projects, notes, and placeable application stations.",function(name,c) show(name,c.project) end)
lab_desktop.register("files","Resource library","Read and edit native notes, code books and contracts (inert text).",function(name,c) show(name,c.project) end)
lab_desktop.register("fabric","Abstract machine","Construct and operate local computational graphs.",function(name) return lab_fabric.open(name) end)
lab_desktop.register("host","Host workbench","Optional host capability catalog. Local functions also available.",function(name) return luanti_ide.open_workbench(name) end)
show=function(name,project,resource,message)
    if not allowed(name) then return end
    local s=state.snapshot();project=choose(s.projects,project)
    local resources={};for k,r in pairs(s.resources) do if r.project==project then resources[k]=r end end
    resource=choose(resources,resource)
    local pkeys,rkeys,akeys=keys(s.projects),keys(resources),keys(apps)
    local pl,rl,al={},{},{}
    for _,k in ipairs(pkeys) do pl[#pl+1]=esc(k.." "..s.projects[k].title) end
    for _,k in ipairs(rkeys) do rl[#rl+1]=esc(k.." "..resources[k].title) end
    for _,k in ipairs(akeys) do al[#al+1]=esc(apps[k].label) end
    local ai=1;for j,k in ipairs(akeys) do if k==selections[name] then ai=j end end
    local pi,ri=1,1;for j,k in ipairs(pkeys) do if k==project then pi=j end end;for j,k in ipairs(rkeys) do if k==resource then ri=j end end
    local form="lab_desktop:"..session..":"..(seq+1)
    log("form_open",{project=project,resource=resource})
    forms[name]={form=form,project=project,resource=resource,revision=resource and resources[resource].revision,pkeys=pkeys,rkeys=rkeys,akeys=akeys}
    local value=resource and resources[resource].value or ""
    local fs="formspec_version[4]size[16,12]label[0.4,0.35;Spatial OS | Desktop]"..
        "label[0.4,0.9;"..esc(ready and "Create a project, store resources, and place applications in your world." or "Storage invalid; read-only recovery.").."]"..
        "textlist[0.4,1.5;5.1,2.5;projects;"..table.concat(pl,",")..";"..pi..";false]"..
        "field[0.4,4.4;3.5,0.8;project_title;New project;]button[4,4.4;1.5,0.8;new_project;Add]"..
        "textlist[0.4,5.5;5.1,2.5;resources;"..table.concat(rl,",")..";"..ri..";false]"..
        "field[0.4,8.35;3.3,0.8;resource_title;New resource;]dropdown[3.9,8.35;1.6,0.8;kind;note,code,contract;1]"..
        "button[0.4,9.35;2.4,0.8;new_resource;Add book]button[3,9.35;2.5,0.8;save;Save book]"..
        "textarea[5.9,1.5;9.6,4.6;body;"..esc(resource and (resources[resource].title.." | revision "..resources[resource].revision) or "Resource editor")..";"..esc(value).."]"..
        "textlist[5.9,6.4;9.6,2.1;applications;"..table.concat(al,",")..";"..ai..";false]"..
        "button[5.9,8.8;2.8,0.8;launch;Open app]button[8.9,8.8;3.2,0.8;place;Place station]button[12.3,8.8;3.2,0.8;confirm;Confirm UI]"..
        "textarea[0.4,10.3;11.5,1.2;;Guidance;"..esc(message or "Books are saved text, not executable code. Select an app and place a station; right-click it later.").."]"..
        "button_exit[12.5,10.8;3,0.8;close;Close]"
    mt.show_formspec(name,form,fs)
end
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,12)~="lab_desktop:" then return false end
    local name=player:get_player_name();local a=forms[name]
    if not a or a.form~=form or not allowed(name) then return true end
    if f.quit then forms[name]=nil;return true end
    local p,r=a.project,a.resource
    local message
    if f.projects then
        local e=mt.explode_textlist_event(f.projects);if e.index and a.pkeys[e.index] then p=a.pkeys[e.index];r=nil end
    elseif f.resources then
        local e=mt.explode_textlist_event(f.resources);if e.index and a.rkeys[e.index] then r=a.rkeys[e.index] end
    elseif f.applications then
        local e=mt.explode_textlist_event(f.applications);if e.index and a.akeys[e.index] then selections[name]=a.akeys[e.index] end
        return true
    elseif f.confirm then log("manual_ui_confirmed",{});message="Desktop confirmed."
    elseif f.launch then
        local app=selections[name] or a.akeys[1];forms[name]=nil;mt.close_formspec(name,form)
        local ok,why=launch(name,app,{project=p});if not ok then show(name,p,r,why) end;return true
    elseif not ready then message="Saved state unavailable; no changes made."
    elseif f.new_project then local k,why=state.project(f.project_title or "");p=k or p;r=nil;message=k and "Project created." or why
    elseif f.new_resource then local k,why=state.resource(p,f.resource_title or "",f.kind or "note","");r=k or r;message=k and "Book created." or why
    elseif f.save then local ok,why=state.write(r,a.revision,f.body or "");message=ok and "Book saved." or why
    elseif f.place then local app=selections[name] or a.akeys[1];local k,why=place(name,p,app,apps[app].label);message=k and "Station placed. Close and right-click the nearby violet block." or why
    else return true end
    if ready and not save() then message="Storage write failed; send the log." end
    show(name,p,r,message);return true
end)
mt.register_node("lab_desktop:station",{description="Spatial application station",tiles={"[fill:16x16:#7855A5^[fill:10x8:3,4:#BFC5DE"},diggable=false,groups={},
    on_rightclick=function(pos,node,player,stack)
        if player and player:is_player() then
            local name=player:get_player_name();local k=mt.get_meta(pos):get_string("station_id");local s=state.snapshot().stations[k]
            if allowed(name) and s and vector.distance(s.position,pos)==0 then
                local ok,why=launch(name,s.app,{project=s.project,station=k});if not ok then mt.chat_send_player(name,why) end
            end
        end;return stack
    end})
mt.register_chatcommand("os",{description="Open the spatial operating desktop",func=function(name) if not allowed(name) then return false,"Local world only." end;show(name);return true end})
mt.register_on_leaveplayer(function(p) local n=p:get_player_name();forms[n]=nil;selections[n]=nil end)
local started=false
mt.register_on_joinplayer(function(player)
    if started or not mt.is_singleplayer() then return end;started=true
    local name=player:get_player_name()
    mt.after(10,function()
        if not allowed(name) then return end
        local checks=model.selftest()
        local fixture=model.new()
        local p1=fixture.project("Fixture")
        local r1=fixture.resource(p1,"Text","note","roundtrip")
        fixture.station(p1,"Station","desktop",{x=1,y=2,z=3})
        local json=mt.write_json(fixture.snapshot())
        local restored=model.new()
        checks.engine_json=json~=nil and restored.restore(mt.parse_json(json))==true and restored.snapshot().resources[r1].value=="roundtrip"
        local p,n=0,0
        for k,v in pairs(checks) do n=n+1;if v then p=p+1 end;log("auto_check",{id=k,status=v and "PASS" or "FAIL"}) end
        log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
        if ready and not next(state.snapshot().projects) then
            local project=state.project("Spatial laboratory")
            state.resource(project,"Welcome","note","Use /os to open the desktop. Place applications as stations. Code books are inert until a reviewed evaluator exists.")
            save();place(name,project,"desktop","Desktop")
        end
        local matched,missing,unloaded=0,0,0
        for id,s in pairs(state.snapshot().stations) do
            local node=mt.get_node_or_nil(s.position)
            if not node or node.name=="ignore" then unloaded=unloaded+1
            elseif node.name=="lab_desktop:station" and mt.get_meta(s.position):get_string("station_id")==id then matched=matched+1
            else missing=missing+1 end
        end
        log("station_bindings",{matched=matched,missing=missing,unloaded=unloaded,status=(not ready or missing>0) and "FAIL" or ((unloaded>0 or matched==0) and "INCOMPLETE" or "PASS")})
        mt.chat_send_player(name,"Spatial OS: /os or right-click the violet desktop station. Native projects and applications do not need the host.")
    end)
end)
log("boot",{restored=raw~="" and ready,ready=ready})
