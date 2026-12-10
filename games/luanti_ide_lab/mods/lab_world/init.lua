local mt=minetest
local pages=dofile(mt.get_modpath(mt.get_current_modname()).."/guide.lua")
local forms={}
local drones={}
local esc=mt.formspec_escape
local session=tostring(os.time()).."-"..mt.get_us_time()
local seq=0
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function log(event,d)
    seq=seq+1;d=d or {};d.build="LAB-011";d.stage="WORLD";d.session=session;d.seq=seq;d.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(d))
    if lab_diagnostics then lab_diagnostics.record(d) end
end
local function guide(name,index)
    if not allowed(name) then return end
    index=math.max(1,math.min(#pages,index or 1))
    local form="lab_world:guide:"..session..":"..(seq+1);log("guide_open",{page=index})
    forms[name]={form=form,page=index};local labels={}
    for _,p in ipairs(pages) do labels[#labels+1]=esc(p.title) end
    mt.show_formspec(name,form,"formspec_version[4]size[15,10]"..
        "label[0.4,0.4;Spatial OS | Player handbook]"..
        "textlist[0.4,1;4.6,7.6;topics;"..table.concat(labels,",")..";"..index..";false]"..
        "textarea[5.3,1;9.2,7.6;;"..esc(pages[index].title)..";"..esc(pages[index].body).."]"..
        "button[0.4,9;2.5,0.8;prev;Previous]button[3.1,9;2.5,0.8;next;Next]button[5.8,9;2.6,0.8;desktop;Desktop]button[8.6,9;2.8,0.8;machines;Machines]button_exit[11.6,9;2.9,0.8;close;Close]")
end
lab_desktop.register("guide","Player handbook","Learn construction, crafting, application interfaces and recovery.",function(name) guide(name,1);return true end)
mt.register_chatcommand("guide",{description="Read the in-world handbook",func=function(name) if not allowed(name) then return false,"Local singleplayer only." end;guide(name,1);return true end})
local specs={
    frame={"Structural frame","#7E9AAE",0},
    panel={"Alloy panel","#A9B6C5",0},
    floor={"Workshop floor","#566978",0},
    lamp={"Amber work lamp","#E4B951",12},
    walkway={"Marked walkway","#508E81",0}
}
local function texture(c) return "[fill:16x16:"..c.."^[fill:12x2:2,2:#344652" end
for name,s in pairs(specs) do
    mt.register_node("lab_world:"..name,{description=s[1],tiles={texture(s[2])},groups={cracky=1,oddly_breakable_by_hand=1},light_source=s[3]})
end
-- This game does not depend on the default game or its hand/tools.
local hand={type="none",wield_image="[fill:16x16:#D0B38C",wield_scale={x=1,y=1,z=2.5},tool_capabilities={full_punch_interval=1,max_drop_level=0,groupcaps={oddly_breakable_by_hand={times={[1]=.4,[2]=.25,[3]=.1},uses=0,maxlevel=1},cracky={times={[1]=.8,[2]=.5,[3]=.3},uses=0,maxlevel=1}},damage_groups={fleshy=1}}}
if mt.registered_items[""] then
    local caps=mt.registered_items[""].tool_capabilities
    if not caps or not caps.groupcaps or not caps.groupcaps.oddly_breakable_by_hand then
        mt.override_item("",{tool_capabilities=hand.tool_capabilities})
    end
else mt.register_item(":",hand) end
local function use(fn)
    return function(stack,user)
        if user and user:is_player() and allowed(user:get_player_name()) then fn(user:get_player_name(),user) end
        return stack
    end
end
local function dismiss(name)
    local o=drones[name];drones[name]=nil
    if o and o:get_pos() then o:remove() end
end
mt.register_entity("lab_world:survey_drone",{
    initial_properties={physical=false,collide_with_objects=false,pointable=true,static_save=false,visual="cube",visual_size={x=.45,y=.28,z=.45},
        textures={texture("#6DCEC0"),texture("#6DCEC0"),texture("#6DCEC0"),texture("#6DCEC0"),texture("#6DCEC0"),texture("#6DCEC0")},glow=5,nametag="Survey companion"},
    on_activate=function(self) self.elapsed=0 end,
    on_step=function(self,dt)
        self.elapsed=(self.elapsed or 0)+dt;if self.elapsed<.25 then return end
        local elapsed=math.min(self.elapsed,.25);self.elapsed=0
        local player=self.owner and mt.get_player_by_name(self.owner)
        if not player or drones[self.owner]~=self.object then self.object:remove();return end
        local p=player:get_pos();local pos=self.object:get_pos()
        if not pos then return end
        local target={x=p.x+1.5,y=p.y+1.25,z=p.z+1.5}
        local delta=vector.subtract(target,pos);local dist=vector.length(delta)
        if dist>20 then dismiss(self.owner);return end
        if dist>.7 then
            local q=vector.add(pos,vector.multiply(delta,math.min(1,elapsed*2/dist)))
            local node=mt.get_node_or_nil(vector.round(q))
            if node and node.name=="air" and not mt.is_protected(vector.round(q),self.owner) then self.object:set_pos(q) end
        end
    end,
    on_rightclick=function(self,player)
        if player and player:is_player() and player:get_player_name()==self.owner then guide(self.owner,9) end
    end
})
local function summon(name,player)
    if drones[name] and drones[name]:get_pos() then dismiss(name);mt.chat_send_player(name,"Survey companion dismissed.");return end
    local p=player:get_pos();local q=vector.add(p,{x=1.5,y=1.25,z=1.5})
    local n=mt.get_node_or_nil(vector.round(q))
    if not n or n.name~="air" or mt.is_protected(vector.round(q),name) then mt.chat_send_player(name,"Move to clear space to summon the companion.");return end
    local o=mt.add_entity(q,"lab_world:survey_drone")
    if o then local lua=o:get_luaentity();if lua then lua.owner=name;drones[name]=o;log("companion_spawned",{}) else o:remove() end end
end
local items={
    console={"Desktop console","#7855A5",function(name) lab_desktop.open(name) end},
    wrench={"Engineer wrench","#D7A748",function(name) lab_machines.open(name) end},
    handbook={"Player handbook","#4CA5BA",function(name) guide(name,1) end},
    beacon={"Survey beacon","#6DCEC0",summon},
    transceiver={"Object transceiver","#28B5B5",function(name) lab_router.open(name) end}
}
for k,s in pairs(items) do
    mt.register_craftitem("lab_world:"..k,{description=s[1],inventory_image=texture(s[2]),stack_max=1,on_use=use(s[3]),on_secondary_use=use(s[3])})
end
local G="lab_foundation:ground";local F="lab_world:frame";local P="lab_world:panel";local L="lab_world:lamp"
local recipes={
    {output=F.." 4",recipe={{G,G}}},
    {output=P.." 4",recipe={{F,F}}},
    {output="lab_world:floor 4",recipe={{P,P}}},
    {output=L.." 2",recipe={{F,P}}},
    {output="lab_world:walkway 2",recipe={{P,G}}},
    {output="lab_world:console",recipe={{F},{P}}},
    {output="lab_world:wrench",recipe={{P},{F}}},
    {output="lab_world:handbook",recipe={{G},{P}}},
    {output="lab_world:beacon",recipe={{L},{F}}},
    {output="lab_world:transceiver",recipe={{L},{P}}}
}
for _,r in ipairs(recipes) do mt.register_craft(r) end
local function inventory(player)
    local inv=player:get_inventory()
    if inv:get_size("main")<32 then inv:set_size("main",32) end
    if inv:get_size("craft")<9 then inv:set_size("craft",9) end
    if inv:get_width("craft")~=3 then inv:set_width("craft",3) end
    if inv:get_size("craftpreview")<1 then inv:set_size("craftpreview",1) end
    player:set_inventory_formspec("formspec_version[4]size[12,10]"..
        "label[0.5,0.4;Spatial OS | Inventory and fabrication]"..
        "button[0.5,1;2.5,0.8;lab_os;Desktop]button[3.2,1;2.5,0.8;lab_machine;Machines]button[5.9,1;2.5,0.8;lab_guide;Handbook]button[8.6,1;2.7,0.8;lab_router;Router]"..
        "list[current_player;craft;0.5,2.1;3,3;]label[4.4,3;Craft result]list[current_player;craftpreview;4.5,3.5;1,1;]"..
        "label[0.5,5.25;Inventory]list[current_player;main;0.5,5.7;8,4;]listring[current_player;main]listring[current_player;craft]")
    local meta=player:get_meta()
    if meta:get_int("lab_world_starter_v1")==0 then
        local kit={G.." 24",F.." 12",P.." 12","lab_world:floor 12","lab_world:lamp 4","lab_world:console","lab_world:wrench","lab_world:handbook","lab_world:beacon"}
        local all=true
        for _,v in ipairs(kit) do if not inv:room_for_item("main",v) then all=false;break end end
        -- Starter grant only in a mostly empty inventory; do not duplicate on full inventory.
        if all and inv:get_list("main") then
            local empty=0;for _,s in ipairs(inv:get_list("main")) do if s:is_empty() then empty=empty+1 end end
            if empty>=#kit then
                for _,v in ipairs(kit) do inv:add_item("main",v) end
                meta:set_int("lab_world_starter_v1",1);log("starter_granted",{})
            else mt.chat_send_player(player:get_player_name(),"Free nine inventory slots and rejoin for the starter kit.") end
        end
    end
end
mt.register_on_joinplayer(function(player)
    if not mt.is_singleplayer() then return end
    inventory(player)
    local name=player:get_player_name()
    mt.after(13,function() if allowed(name) then mt.chat_send_player(name,"Welcome to LAB-011. /guide for help, /machines for construction, /embody for experiments, /router for object transport, /labstatus for automatic results.") end end)
end)
mt.register_on_player_receive_fields(function(player,form,f)
    local name=player:get_player_name()
    if not allowed(name) then return false end
    if form=="" then
        if f.lab_os then lab_desktop.open(name);return true
        elseif f.lab_machine then lab_machines.open(name);return true
        elseif f.lab_guide then guide(name,1);return true
        elseif f.lab_router then lab_router.open(name);return true end
        return false
    end
    if form:sub(1,16)~="lab_world:guide:" then return false end
    local a=forms[name];if not a or a.form~=form then return true end
    if f.quit then forms[name]=nil;return true end
    if f.desktop then forms[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name)
    elseif f.machines then forms[name]=nil;mt.close_formspec(name,form);lab_machines.open(name)
    elseif f.prev then guide(name,a.page-1)
    elseif f.next then guide(name,a.page+1)
    elseif f.topics then local e=mt.explode_textlist_event(f.topics);if e.index and pages[e.index] then guide(name,e.index) end end
    return true
end)
mt.register_on_leaveplayer(function(player) local n=player:get_player_name();forms[n]=nil;dismiss(n) end)
mt.register_on_mods_loaded(function()
    local tests={guide=#pages==11,items=true,recipes=true}
    for k in pairs(specs) do if not mt.registered_nodes["lab_world:"..k] then tests.items=false end end
    for k in pairs(items) do if not mt.registered_items["lab_world:"..k] then tests.items=false end end
    for _,r in ipairs(recipes) do
        local width=#r.recipe[1];local grid={}
        for _,row in ipairs(r.recipe) do for _,name in ipairs(row) do grid[#grid+1]=ItemStack(name) end end
        local result=mt.get_craft_result({method="normal",width=width,items=grid})
        local pass=result and result.item and result.item:to_string()==ItemStack(r.output):to_string()
        if not pass then tests.recipes=false end
        log("recipe_check",{output=r.output,status=pass and "PASS" or "FAIL"})
    end
    local p,n=0,0;for k,v in pairs(tests) do n=n+1;if v then p=p+1 end;log("auto_check",{id=k,status=v and "PASS" or "FAIL"}) end
    log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)


-- Read-only dashboard of already reported automatic results.
local status_forms={}
local function status(name)
 if not allowed(name) then return end
 local rows=lab_diagnostics and lab_diagnostics.snapshot() or {}
 local lines={}
 for _,r in ipairs(rows) do
  local line=r.label..": "..r.status
  if r.passed~=nil then line=line.." ("..r.passed.."/"..r.required..")" end
  if r.prior_failure and r.status~="FAIL" then line=line.." [earlier failure]" end
  if r.manual then line=line.." | UI confirmed" end
  lines[#lines+1]=esc(line)
 end
 local form="lab_world:status:"..session..":"..(seq+1)
 log("status_open",{});status_forms[name]=form
 mt.show_formspec(name,form,"formspec_version[4]size[15,12]"..
  "label[0.5,0.4;Spatial OS | Session diagnostics]"..
  "label[0.5,1.1;"..esc("Engine "..mt.get_version().string.." | LAB-011 diagnostics").."]"..
  "textlist[0.5,1.7;14,8.3;results;"..table.concat(lines,",")..";1;false]"..
  "label[0.5,10.25;Pending means not yet reported. First-boot persistence needs a restart.]"..
  "button[0.5,11;3,0.8;refresh;Refresh]button[3.8,11;3,0.8;desktop;Desktop]button_exit[11.3,11;3.2,0.8;close;Close]")
end
lab_desktop.register("diagnostics","Session diagnostics","Read the automatic results already reported by this session.",function(name) status(name);return true end)
mt.register_chatcommand("labstatus",{description="View current automatic test results",func=function(name)
 if not allowed(name) then return false,"Local singleplayer only." end
 status(name);return true
end})
mt.register_on_player_receive_fields(function(player,form,f)
 if form:sub(1,17)~="lab_world:status:" then return false end
 local name=player:get_player_name()
 if not allowed(name) or status_forms[name]~=form then return true end
 if f.quit then status_forms[name]=nil
 elseif f.refresh then status(name)
 elseif f.desktop then status_forms[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name) end
 return true
end)
mt.register_on_leaveplayer(function(player) status_forms[player:get_player_name()]=nil end)
