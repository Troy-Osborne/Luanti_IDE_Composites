local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local storage=mt.get_mod_storage()
local configs={}
local ready=true
local raw=storage:get_string("bindings")
if raw~="" then
    local ok,v=pcall(mt.parse_json,raw)
    if not ok or type(v)~="table" or v.version~=1 or (v.configs~=nil and type(v.configs)~="table") then ready=false
    else for k,b in pairs(v.configs or {}) do
        local clean=model.validate(b)
        if type(k)~="string" or #k>64 or not clean then ready=false;break end
        configs[k]=clean
    end end
end
local runtime={}
local active={}
local catalogs={}
local monitors={}
local session=tostring(os.time()).."-"..mt.get_us_time()
local seq=0
local esc=mt.formspec_escape
local function log(event,data)
    seq=seq+1;data=data or {};data.build="LAB-005+";data.stage="BINDINGS";data.session=session;data.seq=seq;data.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(data))
    if lab_diagnostics then lab_diagnostics.record(data) end
end
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function save()
    if not ready then return false end
    local s=mt.write_json({version=1,configs=configs});if not s then return false end
    storage:set_string("bindings",s);return true
end
local function binding(k) return configs[k] or {provider="native",capability="math.add",args='{"a":2,"b":3}'} end
local function rt(k) if not runtime[k] then runtime[k]=model.new() end;return runtime[k] end
local function read_catalog(name,provider,done)
    if provider=="native" then done("ok",luanti_ide.local_catalog());return true end
    return luanti_ide.request_capability(name,"catalog",nil,nil,done)
end
local function clean_catalog(v)
    local out={}
    if type(v)=="table" then for _,e in ipairs(v) do
        if #out>=64 then break end
        if type(e)=="table" and type(e.name)=="string" and #e.name<=128 and e.name:match("^[%w_.%-]+$") then
            out[#out+1]={name=e.name,mode=e.mode=="read" and "read" or "effect",input=e.input,description=type(e.description)=="string" and e.description:sub(1,200) or ""}
        end
    end end
    return out
end
local show
local function request(name,k,mode,done)
    if not allowed(name) or not ready then return nil,"unavailable" end
    local b=binding(k);local r=rt(k);local id,why=r.begin(b,mode)
    if not id then return nil,why end
    local function finish(status,result)
        if type(result)=="table" and result.status and result.status~="ok" then status=tostring(result.status) end
        if r.finish(id,status,result,mt.get_us_time()) then
            log("request_result",{station=k,capability=b.capability,status=status,mode=mode})
            if done then done() end
        end
    end
    if b.provider=="native" then
        if mode=="read" then r.finish(id,"rejected",nil,mt.get_us_time());return nil,"native_monitor_not_declared" end
        local result,err=luanti_ide.local_call(name,b.capability,b.args)
        finish(result and (result.ok and "ok" or "rejected") or (err or "rejected"),result)
        return true
    end
    local ok,err=luanti_ide.request_capability(name,mode,b.capability,b.args,finish)
    if not ok then r.finish(id,err,nil,mt.get_us_time());return nil,err end
    return true
end
show=function(name,k,message)
    if not allowed(name) then return end
    local b=binding(k);local r=rt(k);local sample=r.sample()
    local list=catalogs[k] or {};local names={}
    for _,e in ipairs(list) do names[#names+1]=esc(e.name.." ("..e.mode..")") end
    local result="No sample yet."
    if sample then
        local encoded=sample.value~=nil and mt.write_json(sample.value,true) or ""
        result=sample.status.." | age "..string.format("%.1f",math.max(0,mt.get_us_time()-sample.time)/1000000).."s\n"..(encoded or ""):sub(1,12000)
    end
    local form="lab_bindings:"..session..":"..(seq+1);log("form_open",{station=k})
    active[name]={form=form,key=k,list=list}
    local fs="formspec_version[4]size[15,11]label[0.4,0.35;Application binding | "..esc(k).."]"..
        "dropdown[0.4,1.05;3.2,0.8;provider;native,host;"..(b.provider=="host" and 2 or 1).."]"..
        "field[3.9,1.05;10.6,0.8;capability;Capability;"..esc(b.capability).."]"..
        "textarea[0.4,2.05;7,2.5;args;JSON arguments;"..esc(b.args).."]"..
        "textlist[7.7,2.05;6.8,2.5;catalog;"..table.concat(names,",")..";1;false]"..
        "button[0.4,4.8;2.6,0.8;save;Save binding]button[3.2,4.8;2.6,0.8;discover;Discover]button[6,4.8;2.6,0.8;invoke;Invoke once]"..
        "button[8.8,4.8;2.7,0.8;monitor;Start monitor]button[11.7,4.8;2.7,0.8;stop;Stop monitor]"..
        "textarea[0.4,5.9;14.1,3;result;Latest result (refresh to view);"..esc(result).."]"..
        "label[0.4,9.1;"..esc((monitors[k] and "Monitoring while closed" or "Monitor stopped")..(r.busy() and " | Request in flight" or "")).."]"..
        "button[0.4,9.7;2.4,0.8;refresh;Refresh]button[3,9.7;3.1,0.8;confirm;Confirm UI]button[6.3,9.7;3,0.8;desktop;Desktop]button_exit[11.4,9.7;3,0.8;close;Close]"..
        "tooltip[monitor;Host read-only capabilities only. One sample every two seconds. Stops on disconnect or failure.]"
    if message then fs=fs.."tooltip[refresh;"..esc(message:sub(1,400)).."]label[0.4,10.65;"..esc(message:sub(1,120)).."]" end
    mt.show_formspec(name,form,fs)
end
lab_desktop.register("binding","Application binding","Bind a station to any declared native or host capability. Read-only host monitors may run while the form is closed.",function(name,c) show(name,c.station or ("project-"..(c.project or "default")));return true end)
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,13)~="lab_bindings:" then return false end
    local name=player:get_player_name();local a=active[name];if not a or a.form~=form or not allowed(name) then return true end
    local k=a.key
    if f.quit then active[name]=nil;return true end
    local message
    if f.desktop then active[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name);return true
    elseif f.confirm then log("manual_ui_confirmed",{station=k});message="Confirmed."
    elseif f.stop then monitors[k]=nil;message="Monitor stopped; an in-flight read may still complete."
    elseif not ready then message="Invalid stored configuration; read-only recovery."
    elseif f.catalog then
        local e=mt.explode_textlist_event(f.catalog);local item=a.list[e.index]
        if item and not rt(k).busy() then
            monitors[k]=nil;rt(k).invalidate()
            local b=binding(k);local encoded=mt.write_json(item.input)
            configs[k]={provider=b.provider,capability=item.name,args=encoded and encoded:match("^%s*{") and encoded or "{}"};save()
            message="Catalog selection saved. Edit arguments if needed."
        end
    elseif f.save or f.discover then
        if rt(k).busy() then message="Wait for the in-flight request."
        else
            local clean,why=model.validate({provider=f.provider or "",capability=f.capability or "",args=f.args or ""})
            local ok,parsed=pcall(mt.parse_json,clean and clean.args or "")
            if not clean or not ok or type(parsed)~="table" then message=why or "Invalid JSON object."
            else
                monitors[k]=nil;rt(k).invalidate();configs[k]=clean;catalogs[k]=nil;save()
                if f.discover then
                    local pending_form=form
                    local accepted,err=read_catalog(name,clean.provider,function(status,value)
                        catalogs[k]=clean_catalog(value)
                        local current=active[name]
                        if current and current.form==pending_form then show(name,k,"Discovery: "..status) end
                    end)
                    if accepted then return true end;message=err
                else message="Binding saved." end
            end
        end
    elseif f.invoke then
        local accepted,why=request(name,k,"invoke",function()
            local current=active[name];if current and current.form==form then show(name,k,"Request completed.") end
        end)
        if accepted then return true end;message=why
    elseif f.monitor then
        local b=binding(k)
        if b.provider~="host" then message="Only host-declared read-only capabilities are monitorable."
        else
            local eligible=false
            for _,e in ipairs(catalogs[k] or {}) do if e.name==b.capability and e.mode=="read" then eligible=true end end
            if not eligible then message="Discover and select a capability marked read."
            elseif next(monitors) and not monitors[k] then message="One monitor at a time in this build."
            else monitors[k]={name=name,elapsed=2};message="Read monitor started. Close form safely." end
        end
    elseif not f.refresh then return true end
    show(name,k,message);return true
end)
mt.register_globalstep(function(dt)
    for k,m in pairs(monitors) do
        if not allowed(m.name) then monitors[k]=nil
        else
            m.elapsed=m.elapsed+dt
            if m.elapsed>=2 and not rt(k).busy() then
                m.elapsed=0
                local ok,why=request(m.name,k,"read",function()
                    local s=rt(k).sample();if not s or s.status~="ok" then monitors[k]=nil;log("monitor_stopped",{station=k,reason=s and s.status or "no_sample"}) end
                end)
                if not ok and why~="bridge_busy" then monitors[k]=nil;log("monitor_stopped",{station=k,reason=why}) end
            end
        end
    end
end)
mt.register_on_leaveplayer(function(p) local name=p:get_player_name();active[name]=nil;for k,m in pairs(monitors) do if m.name==name then monitors[k]=nil end end end)
mt.register_on_shutdown(function() save();log("shutdown",{}) end)
mt.register_on_mods_loaded(function()
    local tests=model.selftest()
    local sample={provider="host",capability="math.add",args='{"a":2,"b":3}'}
    local encoded=mt.write_json(sample)
    local restored=encoded and model.validate(mt.parse_json(encoded))
    tests.engine_json=restored~=nil and restored.args==sample.args
    local p,n=0,0
    for k,v in pairs(tests) do n=n+1;if v then p=p+1 end;log("auto_check",{id=k,status=v and "PASS" or "FAIL"}) end
    log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
log("boot",{ready=ready,restored=raw~="" and ready})

-- Native capability smoke through the same client used by the application station.
local native_checked=false
mt.register_on_joinplayer(function(player)
    if native_checked or not mt.is_singleplayer() then return end
    native_checked=true;local name=player:get_player_name()
    mt.after(11,function()
        if not allowed(name) then return end
        local result=luanti_ide.local_call(name,"math.add",'{"a":2,"b":3}')
        local ok=type(result)=="table" and result.ok==true and result.result==5
        log("native_integration",{status=ok and "PASS" or "FAIL"})
    end)
end)
