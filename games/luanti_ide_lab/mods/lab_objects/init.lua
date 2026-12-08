-- Stage 01: node metadata owns object state; mod storage owns sequence and test checkpoint.
-- No network, no external dependencies. The test harness is deliberately local-only.
local mt = minetest
local storage = mt.get_mod_storage()
local BUILD = "S01-001"
local NODE = "lab_objects:memory"
local FORM = "lab_objects:inspect:"
local session = tostring(os.time()) .. "-" .. tostring(mt.get_us_time())
local seq = 0
local forms = {}
local checks = {}
local phase_a = {"object_created","object_opened","invalid_rejected","revision_saved","reopen_same"}
local phase_b = {"checkpoint_restored","distinct_identity","primary_unchanged"}
local function log(event, data)
    seq = seq + 1
    data = data or {}
    data.build, data.stage, data.session, data.seq, data.event = BUILD, "S01", session, seq, event
    mt.log("action", "[IDE-LAB] " .. mt.write_json(data))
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
    local raw = storage:get_string("checkpoint")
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
    return {id=id,rev=meta:get_int("revision"),value=meta:get_int("value"),pos=vector.new(pos)}
end
local function matches(a,b)
    return a and b and a.id==b.id and a.rev==b.rev and a.value==b.value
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
    if is_primary(obj) then
        check("object_opened",true)
        local cp=load_checkpoint()
        if cp and cp.session==session then check("reopen_same",matches(obj,cp)==true) end
    end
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
        "textarea[0.5,5;11,2;;Next steps;"..esc(message or
        (is_primary(obj) and "First try abc and Save. Then enter 42 and Save. Reopen the block to inspect it." or
        "Explore any whole number here. This separate object will not alter the primary test.")).."]")
end
mt.register_node(NODE,{
    description="Persistent memory object",
    tiles={"[fill:16x16:#D5A044^[fill:8x8:4,4:#57451F"},
    groups={},
    diggable=false,
    on_rightclick=function(pos,node,player,itemstack)
        if mt.is_singleplayer() and player and player:is_player() then show(player,pos) end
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
    if fields.help then
        log("help_open",{topic="memory_object"})
        show(player,active.pos,"Identity stays the same when edited. Revision increases for each changed value. You can explore another block with /labobject new.")
        return true
    end
    if fields.save then
        local text=fields.value or ""
        local value=#text<=12 and text:match("^%-?%d+$") and tonumber(text) or nil
        if not value or value < -100000 or value > 100000 then
            if is_primary(obj) then check("invalid_rejected",matches(get(active.pos),obj)==true) end
            log("action_rejected",{reason="invalid_integer",id=obj.id,revision=obj.rev})
            show(player,active.pos,"That was not a whole number in range. Nothing changed. Try 42.")
            return true
        end
        if value~=obj.value then
            local meta=mt.get_meta(active.pos)
            meta:set_int("value",value)
            meta:set_int("revision",obj.rev+1)
        end
        local saved=get(active.pos)
        local ok=saved and saved.id==obj.id and saved.value==value
            and saved.rev==obj.rev+(value~=obj.value and 1 or 0)
        log("object_save",{id=obj.id,revision=saved and saved.rev,value=value,ok=ok==true})
        if is_primary(obj) and value==42 and not load_checkpoint() then
            check("revision_saved",ok==true and saved.rev>0)
            if ok and saved.rev>0 then
                saved.session=session
                storage:set_string("checkpoint",mt.write_json(saved))
                log("checkpoint_written",{id=saved.id,revision=saved.rev,value=saved.value})
            end
        end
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
    local node=mt.get_node_or_nil(pos)
    if not node or node.name~="air" or mt.is_protected(pos,player:get_player_name()) then
        return false,"Choose clear, loaded, unprotected space; nothing changed."
    end
    local serial=storage:get_int("next_id")+1
    storage:set_int("next_id",serial)
    local id="memory-"..serial
    mt.set_node(pos,{name=NODE})
    local meta=mt.get_meta(pos)
    meta:set_string("object_id",id)
    meta:set_int("revision",0)
    meta:set_int("value",0)
    meta:set_string("infotext","Memory object "..id.." — right-click")
    local obj=get(pos)
    if not obj or obj.id~=id then return false,"Creation failed; return debug.txt." end
    log("object_created",{id=id,position=mt.pos_to_string(pos),primary=primary})
    if primary then
        storage:set_string("primary_id",id)
        storage:set_string("primary_pos",mt.pos_to_string(pos))
        check("object_created",obj.rev==0 and obj.value==0)
    else
        local cp=load_checkpoint()
        if cp and cp.session~=session then
            check("distinct_identity",obj.id~=cp.id)
            check("primary_unchanged",matches(get(cp.pos),cp)==true)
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
            if not cp then return false,err or "No checkpoint. Save 42 on primary block first." end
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
log("boot",{checkpoint_present=cp~=nil,checkpoint_error=err,previous_checkpoint=cp and {id=cp.id,revision=cp.rev,value=cp.value}})
mt.register_on_shutdown(function()
    log("shutdown",{session_a=summarize(phase_a),session_b=summarize(phase_b)})
end)
