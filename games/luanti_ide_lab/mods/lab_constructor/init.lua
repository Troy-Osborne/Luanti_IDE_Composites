local mt=minetest
local path=mt.get_modpath(mt.get_current_modname())
local topology=dofile(mt.get_modpath("lab_fabric").."/assembly.lua")
local model=assert(loadfile(path.."/model.lua"))(topology)
local storage=mt.get_mod_storage()
local drafts={}
local ready=true
local raw=storage:get_string("drafts")
if raw~="" then
    local ok,v=pcall(mt.parse_json,raw)
    if not ok or type(v)~="table" or v.version~=1 or (v.drafts~=nil and type(v.drafts)~="table") then ready=false
    else for k,s in pairs(v.drafts or {}) do
        local a=model.new();if type(k)~="string" or #k>64 or not a.restore(s) then ready=false;break end;drafts[k]=a
    end end
end
local session=tostring(os.time()).."-"..mt.get_us_time();local seq=0;local forms={};local previews={};local esc=mt.formspec_escape
local function log(event,d)
    seq=seq+1;d=d or {};d.build="LAB-006";d.stage="CONSTRUCTOR";d.session=session;d.seq=seq;d.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(d))
end
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function get(k) if not drafts[k] then drafts[k]=model.new() end;return drafts[k] end
local function save()
    if not ready then return false end
    local d={} for k,a in pairs(drafts) do d[k]=a.snapshot() end
    local encoded=mt.write_json({version=1,drafts=d});if not encoded then return false end
    storage:set_string("drafts",encoded);return true
end
local function clear(name)
    local old=previews[name];if old then for _,obj in ipairs(old) do if obj:get_pos() then obj:remove() end end end;previews[name]=nil
end
mt.register_entity("lab_constructor:preview",{
    initial_properties={physical=false,collide_with_objects=false,pointable=false,static_save=false,visual="cube",visual_size={x=.75,y=.75,z=.75},textures={"[fill:16x16:#75B4B7","[fill:16x16:#75B4B7","[fill:16x16:#75B4B7","[fill:16x16:#75B4B7","[fill:16x16:#75B4B7","[fill:16x16:#75B4B7"},glow=2},
    on_activate=function(self) self.age=0 end,
    on_step=function(self,dt) self.age=(self.age or 0)+dt;if self.age>120 then self.object:remove() end end
})
local function preview(name,b,amount,animated)
    local player=mt.get_player_by_name(name);if not player then return nil,"player_missing" end
    local poses={}
    if animated then local why;poses,why=model.pose(b,amount);if not poses then return nil,why end
    else for id,p in pairs(b.parts) do poses[id]={position=p.position,yaw=0} end end
    clear(name)
    local start=player:get_pos();local d=player:get_look_dir()
    local h=math.sqrt(d.x*d.x+d.z*d.z)
    if h<0.15 then return nil,"look_horizontally_into_clear_space" end
    local base={x=start.x+d.x*4/h,y=start.y+1,z=start.z+d.z*4/h};local list={};previews[name]=list
    for id,p in pairs(poses) do
        local pos=vector.add(base,p.position)
        local node=mt.get_node_or_nil(vector.round(pos))
        if not node or node.name~="air" or mt.is_protected(vector.round(pos),name) then clear(name);return nil,"preview_space_blocked" end
        local obj=mt.add_entity(pos,"lab_constructor:preview")
        if not obj then clear(name);return nil,"preview_unavailable" end
        list[#list+1]=obj;obj:set_yaw(p.yaw or 0)
        obj:set_properties({nametag=id,nametag_color="#FFFFFF"})
    end
    log("preview_created",{parts=#list,kinematic=animated==true})
    return true
end
local deploy_composite
local function show(name,key,message,project)
    if not allowed(name) then return end
    local a=get(key);local s=a.snapshot();local b=s.blueprint;local lines={}
    for k,p in pairs(b.parts) do lines[#lines+1]=k.." @ "..mt.pos_to_string(p.position) end;table.sort(lines)
    for _,j in ipairs(b.joints) do lines[#lines+1]=j.id.." "..j.kind..": "..j.a.."."..j.anchor_a.." -> "..j.b.."."..j.anchor_b end
    local form="lab_constructor:"..session..":"..(seq+1);log("form_open",{key=key,revision=s.revision});forms[name]={form=form,key=key,revision=s.revision,project=project}
    local fs="formspec_version[4]size[16,12]label[0.4,0.35;Entity constructor | "..esc(key).." | revision "..s.revision.."]"..
        "textarea[0.4,1;7.3,4.3;;Parts and joints;"..esc(table.concat(lines,"\n")).."]"..
        "label[8,1;Part / attachment editor]field[8,1.85;3.5,0.8;part;Part ID;arm]field[11.8,1.85;3.7,0.8;anchor;Anchor ID;custom]"..
        "field[8,2.85;2.3,0.8;x;X;1]field[10.6,2.85;2.3,0.8;y;Y;0]field[13.2,2.85;2.3,0.8;z;Z;0]"..
        "button[8,3.65;2.3,0.8;add;Add part]button[10.5,3.65;2.3,0.8;move;Move part]button[13,3.65;2.5,0.8;anchor_set;Set anchor]"..
        "button[8,4.65;3.5,0.8;remove;Remove loose part]button[12,4.65;3.5,0.8;undo;Undo]"..
        "field[0.4,6.05;2.8,0.8;joint;Joint ID;hinge1]dropdown[3.5,6.05;3,0.8;jkind;fixed,hinge,slider;2]"..
        "field[0.4,7.05;3.1,0.8;from;From part;core]field[3.8,7.05;3.1,0.8;fa;Anchor;right]"..
        "field[8,7.05;3.1,0.8;to;To part;arm]field[11.4,7.05;3.1,0.8;ta;Anchor;left]"..
        "button[8,6.05;3.5,0.8;join;Connect anchors]button[12,6.05;3.5,0.8;detach;Detach joint]"..
        "button[0.4,8.15;3.1,0.8;example;Load example]button[3.7,8.15;2.8,0.8;compile;Compile]button[6.7,8.15;3.2,0.8;preview;Show draft]"..
        "field[10.1,8.15;2.3,0.8;amount;Motion -1..1;0.5]button[12.6,8.15;2.9,0.8;pose;Show pose]"..
        "textarea[0.4,9.2;15.1,1.15;;Guidance;"..esc(message or "Add parts and connect anchors. A draft can be disconnected; compile checks topology. Preview cubes are temporary; pose is a limited kinematic model, not physics.").."]"..
        "button[0.4,10.8;3,0.8;clear;Clear preview]button[3.7,10.8;3,0.8;confirm;Confirm UI]button[6.9,10.8;1.9,0.8;desktop;Desktop]"..
        (deploy_composite and "button[9,10.8;3.15,0.8;deploy;Deploy body]" or "").."button_exit[12.4,10.8;3.1,0.8;close;Close]"
    mt.show_formspec(name,form,fs)
end
lab_desktop.register("constructor","Entity constructor","Create parts and arbitrary named anchors, connect joints, validate and preview an assembly.",function(name,c) show(name,c.station or ("project-"..(c.project or "default")),nil,c.project or "default");return true end)
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,16)~="lab_constructor:" then return false end
    local name=player:get_player_name();local s=forms[name];if not s or s.form~=form or not allowed(name) then return true end
    if f.quit then forms[name]=nil;return true end
    if f.desktop then forms[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name);return true end
    local a=get(s.key);local expected=s.revision;local message;local ok,why
    local p={x=tonumber(f.x),y=tonumber(f.y),z=tonumber(f.z)}
    if f.deploy and deploy_composite and ready then
        if a.snapshot().revision~=expected then show(name,s.key,"Draft changed. Review before deploying.",s.project);return true end
        forms[name]=nil
        mt.close_formspec(name,form)
        deploy_composite(name,{project=s.project,draft_key=s.key,revision=expected})
        return true
    elseif f.confirm then log("manual_ui_confirmed",{});message="Confirmed."
    elseif f.clear then clear(name);message="Preview cleared."
    elseif f.preview or f.pose then
        ok,why=preview(name,a.snapshot().blueprint,tonumber(f.amount),f.pose~=nil)
        message=ok and "Preview placed. Close the form to look at it; expires after 2 minutes." or why
    elseif f.compile then
        local c,err=a.compile();if c then local n=0 for _ in pairs(c.clusters) do n=n+1 end;message="Topology compiled: "..n.." rigid clusters, "..#c.moving.." moving joints."
        else message="Compile rejected: "..tostring(err) end
    elseif not ready then message="Saved drafts unavailable; no changes made."
    elseif f.add then ok,why=a.add(expected,f.part,p)
    elseif f.move then ok,why=a.move(expected,f.part,p)
    elseif f.anchor_set then ok,why=a.anchor(expected,f.part,f.anchor,p)
    elseif f.join then ok,why=a.join(expected,f.joint,f.jkind,f.from,f.fa,f.to,f.ta)
    elseif f.detach then ok,why=a.detach(expected,f.joint)
    elseif f.remove then ok,why=a.remove(expected,f.part)
    elseif f.undo then ok,why=a.undo(expected)
    elseif f.example then ok,why=a.example(expected)
    else return true end
    if message==nil then
        if ok then message=save() and "Draft saved." or "Save failed; preserve the log.";log("draft_changed",{key=s.key,revision=a.snapshot().revision})
        else message="Rejected: "..tostring(why)..". No draft change applied." end
    end
    show(name,s.key,message,s.project);return true
end)
mt.register_on_leaveplayer(function(p) local n=p:get_player_name();clear(n);forms[n]=nil end)
mt.register_on_shutdown(function() save();log("shutdown",{}) end)
mt.register_on_mods_loaded(function()
    local tests=model.selftest()
    local draft=model.new();local encoded=mt.write_json(draft.snapshot())
    local restored=model.new()
    tests.engine_empty_json=encoded~=nil and restored.restore(mt.parse_json(encoded))==true
    draft.example(0);local encoded2=mt.write_json(draft.snapshot())
    tests.engine_blueprint_json=encoded2~=nil and restored.restore(mt.parse_json(encoded2))==true and restored.compile()~=nil
    local p,n=0,0
    for k,v in pairs(tests) do n=n+1;if v then p=p+1 end;log("auto_check",{id=k,status=v and "PASS" or "FAIL"}) end
    log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
log("boot",{ready=ready,restored=raw~="" and ready})

-- Other local mods can deploy a copy of a saved draft without modifying it.
local function snapshot(key)
    if not ready then return nil, "draft_storage_unavailable" end
    if type(key) ~= "string" or not drafts[key] then return nil, "unknown_draft" end
    return drafts[key].snapshot()
end

lab_constructor = {
    register_deployer = function(callback)
        assert(type(callback) == "function" and not deploy_composite)
        deploy_composite = callback
    end,
    snapshot = snapshot,
    export_draft = function(key)
        local draft = snapshot(key)
        return draft and draft.blueprint
    end,
}
