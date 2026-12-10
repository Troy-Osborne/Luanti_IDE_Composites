-- Stage 01: node metadata owns object state; mod storage owns sequence and test checkpoint.
-- No network, no external dependencies. The test harness is deliberately local-only.
local mt = minetest
local storage = mt.get_mod_storage()
local BUILD = "LAB-003"
local NODE = "lab_objects:memory"
local FORM = "lab_objects:inspect:"
local session = tostring(os.time()) .. "-" .. tostring(mt.get_us_time())
local seq = 0
local forms = {}
local inspectors = {}
local checks = {}
local ui_confirmed=false
local phase_a = {"object_created","object_opened","invalid_rejected","revision_saved","reopen_same"}
local phase_b = {"checkpoint_restored","distinct_identity","primary_unchanged"}
local function log(event, data)
    seq = seq + 1
    data = data or {}
    data.build, data.stage, data.session, data.seq, data.event = BUILD, "S01", session, seq, event
    mt.log("action", "[IDE-LAB] " .. mt.write_json(data))
    if lab_diagnostics then lab_diagnostics.record(data) end
end
local function check(id, success)
    -- A failure remains visible for this session even if a later retry succeeds.
    if checks[id] ~= false then checks[id] = success == true end
    log("check", {id=id,status=success and "PASS" or "FAIL"})
end
local function summarize(required)
    local passed, failed, missing = 0, {}, {}
    for _, id in ipairs(required) do
        if checks[id] == true then passed = passed + 1
        elseif checks[id] == false then failed[#failed+1] = id
        else missing[#missing+1] = id end
    end
    return {passed=passed,required=#required,failed=failed,missing=missing,
        status=#failed>0 and "FAIL" or (passed==#required and "PASS" or "INCOMPLETE")}
end
local function load_checkpoint()
    local raw = storage:get_string("auto_checkpoint")
    if raw == "" then return nil end
    local data = mt.parse_json(raw)
    if type(data) ~= "table" or type(data.pos) ~= "table" or type(data.id) ~= "string"
        or type(data.rev) ~= "number" or type(data.value) ~= "number"
        or type(data.session) ~= "string" then
        return nil, "Checkpoint is invalid; preserve the world and send the log."
    end
    return data
end
local function get(pos)
    local node = mt.get_node_or_nil(pos)
    if not node or node.name ~= NODE then return nil end
    local meta = mt.get_meta(pos)
    local id = meta:get_string("object_id")
    if id == "" then return nil end
    return {id=id,rev=meta:get_int("revision"),value=meta:get_int("value"),pos=vector.new(pos),kind=meta:get_string("interface_kind")}
end
local function matches(a,b)
    return a and b and a.id==b.id and a.rev==b.rev and a.value==b.value
end
-- Shared production operations: both the player forms and the automatic suite use these.
local function edit_value(pos,expected,text)
    local current=get(pos)
    if not matches(current,expected) then return nil,"stale_revision" end
    local value=type(text)=="string" and #text<=12 and text:match("^%-?%d+$") and tonumber(text) or nil
    if not value or value < -100000 or value > 100000 then return nil,"invalid_integer" end
    local changed=value~=current.value
    if changed then
        local meta=mt.get_meta(pos)
        meta:set_int("value",value)
        meta:set_int("revision",current.rev+1)
    end
    local saved=get(pos)
    if not saved or saved.id~=current.id or saved.value~=value
        or saved.rev~=current.rev+(changed and 1 or 0) then return nil,"write_failed" end
    return saved
end
local function create_at(pos,name)
    local node=mt.get_node_or_nil(pos)
    if not node or node.name~="air" or mt.is_protected(pos,name) then
        return nil,"Choose clear, loaded, unprotected space; nothing changed."
    end
    local serial=storage:get_int("next_id")+1
    storage:set_int("next_id",serial)
    local id="memory-"..serial
    mt.set_node(pos,{name=NODE})
    local meta=mt.get_meta(pos)
    meta:set_string("object_id",id)
    meta:set_int("revision",0)
    meta:set_int("value",0)
    meta:set_string("infotext","Memory object "..id.." - right-click")
    local obj=get(pos)
    if not obj or obj.id~=id then return nil,"Creation failed; return debug.txt." end
    return obj
end
local function is_primary(obj)
    return obj and storage:get_string("primary_id") == obj.id
end
local function primary_pos()
    local raw = storage:get_string("primary_pos")
    if raw == "" then return nil end
    return mt.string_to_pos(raw)
end
local function report()
    local a,b=summarize(phase_a),summarize(phase_b)
    log("report",{session_a=a,session_b=b})
    return "S01 prepare: "..a.status.." ("..a.passed.."/"..a.required.."), restart: "..b.status..
        " ("..b.passed.."/"..b.required.."). Send both session logs."
end
local function show(player,pos,message)
    local name=player:get_player_name()
    local obj=get(pos)
    if not obj then
        mt.chat_send_player(name,"Object unavailable. Return to the memory block or send the log.")
        return
    end
    local id=FORM..session..":"..tostring(seq+1)
    forms[name]={form=id,pos=vector.new(pos),object=obj}
    log("object_open",{id=obj.id,revision=obj.rev,value=obj.value,primary=is_primary(obj)})
    if is_primary(obj) then check("object_opened",true) end
    local esc=mt.formspec_escape
    mt.show_formspec(name,id,
        "formspec_version[4]size[12,7.5]"..
        "label[0.5,0.4;Memory object | Stage 01]"..
        "label[0.5,1.1;Identity: "..esc(obj.id).." | Revision: "..obj.rev.."]"..
        "label[0.5,1.8;This block stores one whole number. Save changes the revision.]"..
        "field[0.5,2.6;10.8,0.8;value;Value (-100000 to 100000);"..obj.value.."]"..
        "button[0.5,3.7;3,0.9;save;Save]"..
        "button[3.8,3.7;3,0.9;help;Help / Why]"..
        "button_exit[7.1,3.7;3,0.9;close;Close]"..
        "button[0.5,4.65;5,0.7;confirm_ui;Confirm interface]"..
        "textarea[0.5,5.55;11,1.6;;Next steps;"..esc(message or
        (is_primary(obj) and "You may edit the value or use Help / Why. For testing, press Confirm interface if the form is readable." or
        "Explore any whole number here. This separate object will not alter the primary test.")).."]")
end
mt.register_node(NODE,{
    description="Persistent memory object",
    tiles={"[fill:16x16:#D5A044^[fill:8x8:4,4:#57451F"},
    groups={},
    diggable=false,
    on_rightclick=function(pos,node,player,itemstack)
        if mt.is_singleplayer() and player and player:is_player() then
            local obj=get(pos)
            if mt.get_meta(pos):get_string("test_fixture")=="yes" then
                mt.chat_send_player(player:get_player_name(),"Reserved automatic persistence fixture. Use the ordinary memory blocks to experiment.")
                return itemstack
            end
            local inspector=obj and inspectors[obj.kind]
            if inspector then inspector(player,pos,obj) else show(player,pos) end
        end
        return itemstack
    end,
})
mt.register_on_player_receive_fields(function(player,form,fields)
    if form:sub(1,#FORM)~=FORM then return false end
    local name=player:get_player_name()
    local active=forms[name]
    if not active or active.form~=form then return true end
    forms[name]=nil
    if fields.quit then return true end
    local obj=get(active.pos)
    if not matches(obj,active.object) or vector.distance(player:get_pos(),active.pos)>8
        or mt.is_protected(active.pos,name) then
        log("action_rejected",{reason="stale_or_unavailable"})
        mt.close_formspec(name,form)
        mt.chat_send_player(name,"Object changed or unavailable. Right-click again; no edit applied.")
        return true
    end
    if fields.confirm_ui then
        ui_confirmed=true
        log("manual_ui_confirmed",{id=obj.id,kind="formspec_button"})
        mt.close_formspec(name,form)
        mt.chat_send_player(name,"Interface confirmed. No object state changed.")
        return true
    end
    if fields.help then
        log("help_open",{topic="memory_object"})
        show(player,active.pos,"Identity stays the same when edited. Revision increases for each changed value. You can explore another block with /labobject new.")
        return true
    end
    if fields.save then
        local saved,reason=edit_value(active.pos,obj,fields.value or "")
        if not saved then
            if reason=="invalid_integer" and is_primary(obj) then
                check("invalid_rejected",matches(get(active.pos),obj)==true)
            end
            log("action_rejected",{reason=reason,id=obj.id,revision=obj.rev})
            show(player,active.pos,reason=="invalid_integer" and
                "That was not a whole number in range. Nothing changed. Try 42." or
                "Object changed or write failed. Reopen it and inspect the value.")
            return true
        end
        local value=saved.value
        local ok=true
        log("object_save",{id=obj.id,revision=saved.rev,value=value,ok=true})
        mt.close_formspec(name,form)
        mt.chat_send_player(name,"Value saved. Right-click again to inspect; /labobject report shows evidence.")
    end
    return true
end)
mt.register_on_leaveplayer(function(player) forms[player:get_player_name()]=nil end)

local function create(player,primary)
    local p=player:get_pos()
    local d=player:get_look_dir()
    local h=math.sqrt(d.x*d.x+d.z*d.z)
    if h<0.15 then return false,"Look horizontally at clear space, then retry." end
    local pos=vector.round({x=p.x+3*d.x/h,y=p.y+1,z=p.z+3*d.z/h})
    local obj,reason=create_at(pos,player:get_player_name())
    if not obj then return false,reason end
    local id=obj.id
    log("object_created",{id=id,position=mt.pos_to_string(pos),primary=primary})
    if primary then
        storage:set_string("primary_id",id)
        storage:set_string("primary_pos",mt.pos_to_string(pos))
        check("object_created",obj.rev==0 and obj.value==0)
    else
        local cp=load_checkpoint()
        if cp and cp.session~=session then
            check("distinct_identity",obj.id~=cp.id)
        end
    end
    return true,"Gold memory block created at "..mt.pos_to_string(pos)..". Right-click it."
end
mt.register_chatcommand("labobject",{
    description="Stage 01 memory test; new, verify, report, help",
    params="[new|verify|report|help]",
    func=function(name,param)
        if not mt.is_singleplayer() then return false,"Use the local singleplayer test world." end
        if param=="report" then return true,report() end
        if param=="help" then return true,"/labobject creates or locates the primary memory. /labobject new creates another. /labobject verify checks the saved checkpoint after restart." end
        local player=mt.get_player_by_name(name)
        if not player then return false,"Player unavailable" end
        if param=="verify" then
            local cp,err=load_checkpoint()
            if not cp then return false,err or "No dedicated test checkpoint yet. Let automatic tests run, then restart." end
            if cp.session==session then return false,"Exit and reopen the same world before verification." end
            local node=mt.get_node_or_nil(cp.pos)
            if not node or node.name=="ignore" then
                return false,"Checkpoint area not loaded. Approach "..mt.pos_to_string(cp.pos).." and retry."
            end
            local actual=get(cp.pos)
            local ok=matches(actual,cp)==true
            check("checkpoint_restored",ok)
            log("checkpoint_compare",{expected_id=cp.id,expected_revision=cp.rev,expected_value=cp.value,
                actual_id=actual and actual.id,actual_revision=actual and actual.rev,actual_value=actual and actual.value,ok=ok})
            return ok,ok and "Restored identity, revision and value. Now /labobject new in clear space." or
                "Saved object differs. Stop and send log; do not recreate the primary."
        end
        if param=="new" then return create(player,false) end
        if param~="" then return false,"Use /labobject help." end
        if storage:get_string("primary_id")~="" then
            local pos=primary_pos()
            return true,"Primary memory already exists at "..(pos and mt.pos_to_string(pos) or "unknown position")..". Right-click it; no duplicate created."
        end
        return create(player,true)
    end,
})
local cp,err=load_checkpoint()
if storage:get_string("checkpoint")~="" then log("legacy_checkpoint_retired",{reason="user-editable object is not an automatic fixture"}) end
log("boot",{checkpoint_present=cp~=nil,checkpoint_error=err,previous_checkpoint=cp and {id=cp.id,revision=cp.rev,value=cp.value}})
mt.register_on_shutdown(function()
    log("shutdown",{session_a=summarize(phase_a),session_b=summarize(phase_b)})
end)


-- Automatic S01 regression suite, once per local server session after join.
-- Test fixtures never overwrite a player's nodes or modify the user's saved checkpoint.
local auto_ids={"object_created","invalid_rejected","revision_saved","reopen_same",
    "noop_revision","stale_rejected","distinct_identity","primary_unchanged",
    "checkpoint_restored","fixture_cleanup"}
local results={}
local started=false
local finished=false
local function auto_check(id,status,detail)
    results[id]=status
    log("auto_check",{id=id,status=status,detail=detail or ""})
end
local function auto_summary()
    local p,f,d=0,0,0
    for _,id in ipairs(auto_ids) do
        if results[id]=="PASS" then p=p+1
        elseif results[id]=="FAIL" then f=f+1 else d=d+1 end
    end
    return {passed=p,failed=f,pending=d,required=#auto_ids,
        status=f>0 and "FAIL" or (d>0 and "INCOMPLETE" or "PASS"),
        manual_formspec=ui_confirmed and "CONFIRMED" or "PENDING"}
end
local function auto_finish(name)
    finished=true
    local summary=auto_summary()
    log("auto_summary",summary)
    mt.chat_send_player(name,"Automatic S01: "..summary.status.." ("..summary.passed.."/"..summary.required..
        "). Right-click the gold memory block and use Confirm interface if available. You may exit normally.")
end
local function find_air(player,count)
    local p=vector.round(player:get_pos())
    local positions={}
    for radius=3,6 do
        for _,offset in ipairs({{radius,0},{-radius,0},{0,radius},{0,-radius}}) do
            local pos={x=p.x+offset[1],y=p.y+1,z=p.z+offset[2]}
            local node=mt.get_node_or_nil(pos)
            if node and node.name=="air" and not mt.is_protected(pos,player:get_player_name()) then
                positions[#positions+1]=pos
                if #positions==count then return positions end
            end
        end
    end
end
local function read_auto_checkpoint()
    local raw=storage:get_string("auto_checkpoint")
    if raw=="" then return nil end
    local ok,cp=pcall(mt.parse_json,raw)
    if not ok or type(cp)~="table" or type(cp.pos)~="table" or
        type(cp.id)~="string" or type(cp.rev)~="number" or type(cp.value)~="number"
        or type(cp.session)~="string" then return nil,"invalid automatic checkpoint" end
    return cp
end
local function run_auto(name,attempt)
    local player=mt.get_player_by_name(name)
    if not player then return end
    local cp,err=load_checkpoint()
    if not cp and not err then cp,err=read_auto_checkpoint() end
    if err then
        auto_check("checkpoint_restored","FAIL",err)
        return auto_finish(name)
    end
    if cp then
        local node=mt.get_node_or_nil(cp.pos)
        if not node or node.name=="ignore" then
            if attempt<15 then
                -- Request loading the checkpoint once; no forced permanent mapblock.
                if attempt==1 then mt.emerge_area(cp.pos,cp.pos) end
                mt.after(1,run_auto,name,attempt+1)
                return
            end
            auto_check("checkpoint_restored","PENDING","checkpoint area not loaded")
            return auto_finish(name)
        end
    end
    local positions=find_air(player,2)
    if not positions then
        if attempt<15 then mt.after(1,run_auto,name,attempt+1); return end
        log("auto_deferred",{reason="no safe loaded fixture positions"})
        return auto_finish(name)
    end
    if cp and cp.session~=session then
        local actual=get(cp.pos)
        if actual and actual.id==cp.id and not is_primary(actual) then
            mt.get_meta(cp.pos):set_string("test_fixture","yes")
        end
        auto_check("checkpoint_restored",matches(actual,cp)==true and "PASS" or "FAIL")
        log("auto_checkpoint_compare",{expected_id=cp.id,expected_revision=cp.rev,expected_value=cp.value,
            actual_id=actual and actual.id,actual_revision=actual and actual.rev,
            actual_value=actual and actual.value})
    else
        auto_check("checkpoint_restored","PENDING","requires a later normal restart")
    end

    local fixtures={}
    local retained=nil
    local function fixture(pos)
        local obj,reason=create_at(pos,name)
        if not obj then error(reason) end
        fixtures[#fixtures+1]={pos=pos,id=obj.id}
        return obj
    end
    local ok,err_run=pcall(function()
        local a=fixture(positions[1])
        auto_check("object_created",a.rev==0 and a.value==0 and "PASS" or "FAIL")
        local invalid,reason=edit_value(a.pos,a,"abc")
        auto_check("invalid_rejected",not invalid and reason=="invalid_integer" and
            matches(get(a.pos),a)==true and "PASS" or "FAIL")
        local saved=edit_value(a.pos,a,"42")
        auto_check("revision_saved",saved and saved.id==a.id and saved.rev==1 and
            saved.value==42 and "PASS" or "FAIL")
        if not saved then error("fixture edit failed") end
        auto_check("reopen_same",matches(get(a.pos),saved)==true and "PASS" or "FAIL")
        local same=edit_value(a.pos,saved,"42")
        auto_check("noop_revision",matches(same,saved)==true and "PASS" or "FAIL")
        local stale,why=edit_value(a.pos,a,"99")
        auto_check("stale_rejected",not stale and why=="stale_revision" and
            matches(get(a.pos),saved)==true and "PASS" or "FAIL")
        local b=fixture(positions[2])
        auto_check("distinct_identity",b.id~=a.id and (not cp or b.id~=cp.id) and "PASS" or "FAIL")
        local edited=edit_value(b.pos,b,"99")
        auto_check("primary_unchanged",edited and edited.value==99 and edited.rev==1 and
            matches(get(a.pos),saved)==true and (not cp or matches(get(cp.pos),cp)==true)
            and "PASS" or "FAIL")
        if not cp then
            saved.session=session
            storage:set_string("auto_checkpoint",mt.write_json(saved))
            retained=a.id
            mt.get_meta(a.pos):set_string("test_fixture","yes")
            log("auto_checkpoint_written",{id=a.id,revision=saved.rev,value=saved.value})
        end
    end)
    if not ok then log("auto_exception",{reason=tostring(err_run)}) end
    local cleaned=true
    for _,entry in ipairs(fixtures) do
        if entry.id~=retained then
            local current=get(entry.pos)
            if current and current.id==entry.id then
                mt.remove_node(entry.pos)
                local after=mt.get_node_or_nil(entry.pos)
                if not after or after.name~="air" then cleaned=false end
            else cleaned=false end
        end
    end
    auto_check("fixture_cleanup",cleaned and "PASS" or "FAIL",
        retained and "one checkpoint retained for next boot" or "temporary fixtures removed")
    if not ok then
        for _,id in ipairs(auto_ids) do
            if results[id]==nil then auto_check(id,"FAIL","suite interrupted") end
        end
    end
    -- Reuse the existing primary for the human-only UI check. Otherwise offer a
    -- dedicated visible object, without overwriting existing terrain.
    local primary=primary_pos()
    if not primary then
        local candidate=find_air(player,1)
        if candidate then
            local obj=create_at(candidate[1],name)
            if obj then
                storage:set_string("primary_id",obj.id)
                storage:set_string("primary_pos",mt.pos_to_string(obj.pos))
                primary=obj.pos
            end
        end
    end
    if primary then
        log("manual_target",{position=mt.pos_to_string(primary)})
        mt.chat_send_player(name,"Interface check: right-click the gold memory block at "..mt.pos_to_string(primary)..".")
    end
    auto_finish(name)
end
mt.register_on_joinplayer(function(player)
    if started or not mt.is_singleplayer() then return end
    started=true
    mt.after(2,run_auto,player:get_player_name(),1)
end)
mt.register_chatcommand("labauto",{
    description="Report the automatic test result; tests run at join",
    func=function()
        local summary=auto_summary()
        log("auto_report",summary)
        return true,"Automatic S01: "..summary.status.." ("..summary.passed.."/"..summary.required..")."
    end
})
mt.register_on_shutdown(function()
    log("auto_shutdown",auto_summary())
end)


-- Trusted game-mod API for S02. The original primary memory is not retagged.
lab_objects_api={
    read=get,
    register_inspector=function(kind,handler)
        assert(type(kind)=="string" and kind~="" and not inspectors[kind] and type(handler)=="function")
        inspectors[kind]=handler
    end,
    create=function(pos,name,kind)
        if not inspectors[kind] then return nil,"unknown_interface" end
        local obj,why=create_at(pos,name)
        if not obj then return nil,why end
        local meta=mt.get_meta(pos)
        meta:set_string("interface_kind",kind)
        meta:set_string("infotext",kind.." | "..obj.id.." - right-click")
        return get(pos)
    end,
    edit=function(pos,name,expected,value)
        if mt.is_protected(pos,name) then return nil,"denied" end
        return edit_value(pos,expected,tostring(value))
    end,
    remove_fixture=function(pos,name,id)
        local obj=get(pos)
        if not obj or obj.id~=id or not inspectors[obj.kind] or mt.is_protected(pos,name) then return false end
        mt.remove_node(pos)
        local node=mt.get_node_or_nil(pos)
        return node and node.name=="air"
    end
}
