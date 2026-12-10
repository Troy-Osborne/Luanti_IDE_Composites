-- S02 candidate, local-only. External descriptors are not accepted yet.
local mt=minetest
local path=mt.get_modpath(mt.get_current_modname())
local descriptor=dofile(path.."/descriptor.lua")
local ui=assert(loadfile(path.."/interface.lua"))(descriptor)
local registry=ui.new()
local objects=lab_objects_api
local storage=mt.get_mod_storage()
local session=tostring(os.time()).."-"..tostring(mt.get_us_time())
local seq=0
local active={}
local positions={}
local confirmed={}
local results={}
local form_prefix="lab_interfaces:"..session..":"
local kinds={"memory","counter"}
local function log(event,data)
    seq=seq+1
    data=data or {}
    data.build,data.stage,data.session,data.seq,data.event="LAB-003","S02",session,seq,event
    mt.log("action","[IDE-LAB] "..mt.write_json(data))
    if lab_diagnostics then lab_diagnostics.record(data) end
end
local function locate(id,actor,kind)
    local p=positions[id]
    local player=mt.get_player_by_name(actor)
    if not p or not player or not mt.is_singleplayer() or vector.distance(player:get_pos(),p)>8
        or mt.is_protected(p,actor) then return nil end
    local obj=objects.read(p)
    if not obj or obj.id~=id or obj.kind~=kind then return nil end
    return obj,p
end
local function register(kind)
    local controls={
        {id="revision",kind="readout",label="Revision",help="Increases only when a value changes.",resource="revision"},
        {id="value",kind="readout",label="Current value",help="The stored integer.",resource="value"}
    }
    if kind=="memory" then
        controls[#controls+1]={id="edit",kind="integer",label="New value",help="Whole number from -100000 to 100000.",resource="value",min=-100000,max=100000}
    else
        controls[#controls+1]={id="step",kind="action",label="Increment by one",help="Increase the current value by one.",capability="increment"}
    end
    local d={version=1,id=kind,title=kind=="memory" and "Memory inspector" or "Counter controls",
        help=kind=="memory" and "Inspect or edit persistent state." or "Operate a counter using a declared action.",controls=controls}
    assert(registry.register(kind,d,{
        snapshot=function(id,actor)
            local o=locate(id,actor,kind)
            if not o then return nil end
            return {id=o.id,revision=o.rev,values={value=o.value,revision=o.rev}}
        end,
        authorize=function(id,actor,request)
            return locate(id,actor,kind)~=nil and
                ((kind=="memory" and request.kind=="write" and request.resource=="value") or
                 (kind=="counter" and request.kind=="invoke" and request.capability=="increment"))
        end,
        apply=function(id,actor,request)
            local o,p=locate(id,actor,kind)
            if not o or o.rev~=request.expected_revision then return nil,"stale_revision" end
            local value
            if kind=="memory" and request.kind=="write" and request.resource=="value" then value=request.value
            elseif kind=="counter" and request.kind=="invoke" and request.capability=="increment" then value=o.value+1
            else return nil,"denied" end
            local saved,why=objects.edit(p,actor,o,value)
            return saved~=nil,why
        end
    }))
end
for _,kind in ipairs(kinds) do register(kind) end

local function close(name)
    local old=active[name]
    if old then registry.close(old.ticket); active[name]=nil end
end
local function show(player,pos,obj,page,message)
    local name=player:get_player_name()
    close(name)
    positions[obj.id]=vector.new(pos)
    local ticket,view=registry.open(obj.kind,obj.id,name)
    if not ticket then mt.chat_send_player(name,"Interface unavailable: "..tostring(view)); return end
    local fs,map,p=ui.render(view,page,mt.formspec_escape,message)
    log("interface_open",{object=obj.id,provider=obj.kind,revision=obj.rev})
    local form=form_prefix..seq
    active[name]={ticket=ticket,form=form,map=map,pos=vector.new(pos),id=obj.id,kind=obj.kind,page=p}
    mt.show_formspec(name,form,fs)
end
for _,kind in ipairs(kinds) do
    objects.register_inspector(kind,function(player,pos,obj) show(player,pos,obj,1) end)
end
mt.register_on_player_receive_fields(function(player,form,fields)
    if form:sub(1,#form_prefix)~=form_prefix then return false end
    local name=player:get_player_name()
    local a=active[name]
    if not a or a.form~=form then return true end
    if fields.quit then close(name); return true end
    local obj=locate(a.id,name,a.kind)
    if not obj then
        close(name); mt.close_formspec(name,form)
        mt.chat_send_player(name,"Object unavailable. Return to it and right-click again.")
        return true
    end
    if fields.confirm then
        confirmed[a.kind]=true
        log("manual_ui_confirmed",{provider=a.kind,object=a.id})
        close(name); mt.close_formspec(name,form)
        mt.chat_send_player(name,"Interface confirmed. No state changed.")
        return true
    end
    if fields.help or fields.prev or fields.next then
        show(player,a.pos,obj,a.page+(fields.next and 1 or (fields.prev and -1 or 0)),
            fields.help and "Memory edits store a number; counter actions increment it. Hover a control for help." or nil)
        return true
    end
    local control,raw=ui.decode(a.map,fields)
    if not control then return true end
    local ok,why=registry.dispatch(a.ticket,name,control,raw)
    log("action_outcome",{provider=a.kind,control=control,status=ok and "PASS" or "REJECTED",reason=why})
    local latest=objects.read(a.pos)
    if latest and latest.id==a.id then
        show(player,a.pos,latest,a.page,ok and "Action applied. Inspect the updated value." or
            ("Action rejected: "..tostring(why)..". Inspect the current value and retry."))
    else close(name); mt.close_formspec(name,form) end
    return true
end)
mt.register_on_leaveplayer(function(player) close(player:get_player_name()) end)
local function safe_positions(player,n)
    local p=vector.round(player:get_pos())
    local out={}
    for r=2,5 do
        for _,d in ipairs({{r,0},{-r,0},{0,r},{0,-r}}) do
            local q={x=p.x+d[1],y=p.y+1,z=p.z+d[2]}
            local node=mt.get_node_or_nil(q)
            if node and node.name=="air" and not mt.is_protected(q,player:get_player_name()) then
                out[#out+1]=q
                if #out==n then return out end
            end
        end
    end
end
local required={"memory_write","stale_rejected","counter_action","independence","ticket_replay","invalid_input","render","cleanup"}
local function check(id,ok)
    results[id]=ok and "PASS" or "FAIL"
    log("auto_check",{id=id,status=results[id]})
end
local function summary()
    local p,f=0,0
    for _,id in ipairs(required) do
        if results[id]=="PASS" then p=p+1 elseif results[id]=="FAIL" then f=f+1 end
    end
    return {passed=p,failed=f,pending=#required-p-f,required=#required,
        status=f>0 and "FAIL" or (p==#required and "PASS" or "INCOMPLETE"),
        manual_memory=confirmed.memory==true,manual_counter=confirmed.counter==true}
end
local function demos(player)
    local name=player:get_player_name()
    for _,kind in ipairs(kinds) do
        local raw=storage:get_string("demo_"..kind)
        if raw~="" then
            local p=mt.string_to_pos(raw)
            if p then mt.chat_send_player(name,kind.." demo: "..mt.pos_to_string(p)) end
        else
            local p=safe_positions(player,1)
            if p then
                local o=objects.create(p[1],name,kind)
                if o then
                    storage:set_string("demo_"..kind,mt.pos_to_string(p[1]))
                    mt.chat_send_player(name,kind.." demo: "..mt.pos_to_string(p[1]).." (gold block)")
                end
            end
        end
    end
end
local started=false
local function run(name,attempt)
    local player=mt.get_player_by_name(name)
    if not player then return end
    local p=safe_positions(player,2)
    if not p then
        if attempt<10 then mt.after(1,run,name,attempt+1)
        else log("auto_summary",summary()); mt.chat_send_player(name,"S02 pending: no loaded fixture space.") end
        return
    end
    local fixtures={}
    local function fixture(pos,kind)
        local o=assert(objects.create(pos,name,kind))
        fixtures[#fixtures+1]=o
        positions[o.id]=vector.new(pos)
        return o
    end
    local ok,err=pcall(function()
        local a=fixture(p[1],"memory")
        local b=fixture(p[2],"counter")
        local t,v=registry.open("memory",a.id,name)
        local stale=assert(registry.open("memory",a.id,name))
        local rendered,map=ui.render(v,1,mt.formspec_escape)
        check("render",rendered:find("Memory inspector",1,true)~=nil and map.act_3.id=="edit")
        check("memory_write",registry.dispatch(t,name,"edit","42")==true and objects.read(a.pos).value==42)
        local repeat_ok,repeat_err=registry.dispatch(t,name,"edit","43")
        check("ticket_replay",not repeat_ok and repeat_err=="invalid_ticket")
        local stale_ok,stale_err=registry.dispatch(stale,name,"edit","43")
        check("stale_rejected",not stale_ok and stale_err=="stale_revision")
        local invalid=assert(registry.open("memory",a.id,name))
        local bad,why=registry.dispatch(invalid,name,"edit","abc")
        check("invalid_input",not bad and why=="invalid_value" and objects.read(a.pos).value==42)
        local c=assert(registry.open("counter",b.id,name))
        check("counter_action",registry.dispatch(c,name,"step",nil)==true and objects.read(b.pos).value==1)
        check("independence",objects.read(a.pos).value==42 and objects.read(a.pos).rev==1 and
            objects.read(b.pos).rev==1 and a.id~=b.id)
    end)
    if not ok then log("auto_exception",{reason=tostring(err)}) end
    local cleaned=true
    for _,o in ipairs(fixtures) do
        if not objects.remove_fixture(o.pos,name,o.id) then cleaned=false end
        positions[o.id]=nil
    end
    check("cleanup",cleaned and #fixtures==2)
    if not ok then for _,id in ipairs(required) do if not results[id] then check(id,false) end end end
    log("auto_summary",summary())
    demos(player)
    mt.chat_send_player(name,"S02 automatic: "..summary().status..". Right-click both demo blocks and confirm each interface.")
end
mt.register_on_joinplayer(function(player)
    if not started and mt.is_singleplayer() then started=true; mt.after(5,run,player:get_player_name(),1) end
end)
mt.register_chatcommand("labinterfaces",{
    description="Locate the S02 demonstration interfaces",
    func=function(name)
        local player=mt.get_player_by_name(name)
        if not player or not mt.is_singleplayer() then return false,"Local test only." end
        demos(player)
        return true,"Right-click the two labelled gold blocks. No data entry required."
    end
})
log("boot",{})
mt.register_on_shutdown(function() log("auto_shutdown",summary()) end)
