local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local labs,forms={},{}
local session=tostring(os.time()).."-"..mt.get_us_time()
local seq=0
local esc=mt.formspec_escape
local function log(event,d)
    seq=seq+1;d=d or {};d.stage="PACKETS";d.build="LAB-008";d.session=session;d.seq=seq;d.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(d))
    if lab_diagnostics then lab_diagnostics.record(d) end
end
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function get(key)
    if not labs[key] then
        local a=model.new();a.queue("input","integer",8);a.queue("output","integer",4)
        a.push("input",4);a.push("input",7);labs[key]={api=a}
    end
    return labs[key]
end
local function show(name,key,message)
    if not allowed(name) then return end
    local lab=get(key);local s=lab.api.snapshot();local lines={}
    for _,q in ipairs({"input","output"}) do
        local v=s.queues[q]
        lines[#lines+1]=q.." "..#v.items.."/"..v.capacity..(v.reserved and " | reserved by "..v.reserved or "")
        for _,id in ipairs(v.items) do
            local p=s.packets[id];lines[#lines+1]="  "..p.id.." = "..tostring(p.value).." | "..p.operation.." | parents "..table.concat(p.parents,",")
        end
    end
    local form="lab_packets:"..session..":"..(seq+1);log("form_open",{});forms[name]={form=form,key=key}
    local fs="formspec_version[4]size[14,10]label[0.5,0.35;Packet execution bench | session-only]"..
        "label[0.5,0.95;Reserve before executing. Cancel retains the input. Commit creates one derived packet.]"..
        "textarea[0.5,1.55;13,3.8;;Queues and provenance;"..esc(table.concat(lines,"\n")).."]"..
        "field[0.5,6;3.2,0.8;value;Input integer;5]button[4,6;2.6,0.8;push;Enqueue]"..
        "dropdown[7,6;3,0.8;operation;increment,copy;1]button[10.3,6;3.1,0.8;reserve;Reserve]"..
        "button[0.5,7.1;3,0.8;commit;Commit]button[3.8,7.1;3,0.8;cancel;Cancel]button[7.1,7.1;3,0.8;duplicate;Repeat commit]"..
        "label[0.5,8.05;"..esc(message or "This bounded bench is disposable on shutdown. It is not a durable packet store yet.").."]"..
        "button[0.5,8.75;3,0.8;confirm;Confirm UI]button[3.8,8.75;3,0.8;desktop;Desktop]button_exit[10.5,8.75;3,0.8;close;Close]"
    mt.show_formspec(name,form,fs)
end
lab_desktop.register("packets","Packet execution bench","Explore typed queues, reservations, cancellation and packet provenance.",function(name,c) show(name,c.station or ("project-"..(c.project or "default")));return true end)
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,12)~="lab_packets:" then return false end
    local name=player:get_player_name();local a=forms[name];if not a or a.form~=form or not allowed(name) then return true end
    if f.quit then forms[name]=nil;return true end
    if f.desktop then forms[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name);return true end
    local lab=get(a.key);local api=lab.api;local ok,why
    if f.confirm then log("manual_ui_confirmed",{});show(name,a.key,"Confirmed.");return true
    elseif f.push then ok,why=api.push("input",tonumber(f.value))
    elseif f.reserve then ok,why=api.begin("input","output",f.operation);if ok then lab.job=ok end
    elseif f.commit then ok,why=api.commit(lab.job);if ok then lab.last=lab.job;lab.job=nil end
    elseif f.cancel then ok,why=api.cancel(lab.job);if ok then lab.job=nil end
    elseif f.duplicate then ok,why=api.commit(lab.last)
    else return true end
    log("bench_operation",{status=ok and "ok" or "rejected",reason=why})
    show(name,a.key,ok and ("Operation accepted"..(why and " ("..why..")" or "")) or ("Rejected: "..tostring(why)));return true
end)
mt.register_on_leaveplayer(function(player) forms[player:get_player_name()]=nil end)
mt.register_on_mods_loaded(function()
    local r=model.selftest();local p,n=0,0
    for k,v in pairs(r) do n=n+1;if v==true then p=p+1 end;log("auto_check",{id=k,status=v==true and "PASS" or "FAIL"}) end
    log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
