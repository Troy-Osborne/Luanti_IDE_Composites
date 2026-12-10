local mt=minetest
local model=dofile(mt.get_modpath(mt.get_current_modname()).."/model.lua")
local storage=mt.get_mod_storage()
local configs={}
local ready=true
local raw=storage:get_string("panels")
if raw~="" then
    local ok,v=pcall(mt.parse_json,raw)
    if not ok or type(v)~="table" or v.version~=1 or (v.panels~=nil and type(v.panels)~="table") then ready=false
    else
        local n=0
        for k,p in pairs(v.panels or {}) do
            n=n+1
            if n>64 or type(k)~="string" or #k>64 or type(p)~="table" or (p.provider~="native" and p.provider~="host") or type(p.capability)~="string" or #p.capability>128 or (p.values~=nil and type(p.values)~="table") then ready=false;break end
            configs[k]={provider=p.provider,capability=p.capability,values=p.values or {}}
        end
    end
end
local esc=mt.formspec_escape
local session=tostring(os.time()).."-"..mt.get_us_time()
local seq=0
local active={}
local catalogs={}
local results={}
local pending={}
local function log(event,d)
    seq=seq+1;d=d or {};d.stage="PANELS";d.build="LAB-007";d.session=session;d.seq=seq;d.event=event
    mt.log("action","[IDE-LAB] "..mt.write_json(d))
    if lab_diagnostics then lab_diagnostics.record(d) end
end
local function allowed(name) return mt.is_singleplayer() and mt.get_player_by_name(name)~=nil end
local function save()
    if not ready then return false end
    local encoded=mt.write_json({version=1,panels=configs})
    if not encoded then return false end
    storage:set_string("panels",encoded);return true
end
local function catalog(v)
    local out={}
    if type(v)=="table" then for _,e in ipairs(v) do
        if #out>=64 then break end
        if type(e)=="table" and type(e.name)=="string" and #e.name<=128 and e.name:match("^[%w_.%-]+$") then
            local schema=model.validate(e.panel)
            if schema then out[#out+1]={name=e.name,schema=schema,mode=e.mode=="read" and "read" or "effect"} end
        end
    end end
    table.sort(out,function(a,b)return a.name<b.name end)
    return out
end
local function entry(k,p)
    for _,e in ipairs(catalogs[k] or {}) do if e.name==p.capability then return e end end
end
local function get(k)
    return configs[k] or {provider="native",capability="math.add",values={a=2,b=3}}
end
local function result_text(k)
    local r=results[k];if not r then return "No invocation yet." end
    local ok,s=pcall(mt.write_json,r.value,true)
    return r.status.." | "..(ok and type(s)=="string" and s or ""):sub(1,8000)
end
local function show(name,k,message)
    if not allowed(name) then return end
    local p=get(k);local e=entry(k,p);local choices={}
    for _,v in ipairs(catalogs[k] or {}) do choices[#choices+1]=esc(v.name.." ("..v.mode..")") end
    local form="lab_panels:"..session..":"..(seq+1);log("form_open",{station=k})
    active[name]={form=form,key=k,provider=p.provider,capability=p.capability,list=catalogs[k] or {},schema=e and e.schema}
    local fs="formspec_version[4]size[15,12]label[0.5,0.35;Application control panel | "..esc(k).."]"..
        "dropdown[0.5,1;3.4,0.8;provider;native,host;"..(p.provider=="native" and 1 or 2).."]"..
        "button[4.1,1;2.6,0.8;discover;Discover]button[7,1;3,0.8;desktop;Desktop]button[10.2,1;4.2,0.8;confirm;Confirm UI]"..
        (e and model.render(e.schema,p.values,esc) or "label[0.5,2.4;Discover a provider then select a declared panel below.]")..
        "textlist[0.5,7.4;7,2.2;catalog;"..table.concat(choices,",")..";1;false]"..
        "textarea[7.8,7.4;6.7,2.2;;Result;"..esc(result_text(k)).."]"..
        "button[0.5,9.9;3.5,0.8;save;Save controls]button[4.3,9.9;3.5,0.8;invoke;Invoke once]button[8.1,9.9;2.5,0.8;refresh;Refresh]button_exit[11.4,9.9;3,0.8;close;Close]"..
        "textarea[0.5,10.9;14,0.8;;Guidance;"..esc(message or "Only explicitly declared scalar controls appear here. Other capabilities remain accessible from Application binding.").."]"
    mt.show_formspec(name,form,fs)
end
local function open(name,c)
    local k=c.station or ("project-"..(c.project or "default"))
    if not catalogs[k] and get(k).provider=="native" then catalogs[k]=catalog(luanti_ide.local_catalog()) end
    show(name,k);return true
end
lab_desktop.register("panels","Control panels","Build a typed control panel from an application's declared operation.",open)
mt.register_on_player_receive_fields(function(player,form,f)
    if form:sub(1,11)~="lab_panels:" then return false end
    local name=player:get_player_name();local a=active[name]
    if not a or a.form~=form or not allowed(name) then return true end
    local k=a.key;local p=get(k);local message
    if f.quit then active[name]=nil;return true
    elseif f.desktop then active[name]=nil;mt.close_formspec(name,form);lab_desktop.open(name);return true
    elseif f.confirm then log("manual_ui_confirmed",{});message="Confirmed."
    elseif f.refresh then message="Refreshed."
    elseif not ready then message="Saved configuration unavailable."
    elseif pending[k] then message="A request is in flight."
    elseif f.discover then
        local provider=f.provider
        if provider~="native" and provider~="host" then message="Choose a provider."
        else
            local function done(status,value)
                pending[k]=nil
                if status=="ok" then
                    catalogs[k]=catalog(value)
                    if get(k).provider~=provider then configs[k]={provider=provider,capability="",values={}};save() end
                end
                results[k]={status=status,value=nil}
                -- Never steal the player's screen on asynchronous completion.
                if allowed(name) then mt.chat_send_player(name,"Panel discovery: "..status..". Refresh the panel.") end
            end
            if provider=="native" then done("ok",luanti_ide.local_catalog());message="Select a declared panel."
            else
                pending[k]=true
                local ok,why=luanti_ide.request_capability(name,"catalog",nil,nil,done)
                if not ok then pending[k]=nil;message=why else message="Discovery running; Refresh after notification." end
            end
        end
    elseif f.catalog then
        local x=mt.explode_textlist_event(f.catalog);local e=a.list[x.index]
        if e and a.provider==p.provider and a.list==catalogs[k] then
            local values={};for _,field in ipairs(e.schema.fields) do values[field.key]=field.default end
            configs[k]={provider=p.provider,capability=e.name,values=values};save();message="Panel selected."
        else message="Catalog changed; refresh."
        end
    elseif f.save or f.invoke then
        if not a.schema or a.provider~=p.provider or a.capability~=p.capability or a.list~=catalogs[k] then message="Discover and select a current panel."
        else
            local values,why=model.decode(a.schema,f)
            if not values then message=why
            else
                local args=next(values) and mt.write_json(values) or "{}"
                configs[k]={provider=p.provider,capability=p.capability,values=values}
                if not args or not save() then message="Save failed; operation not invoked."
                elseif f.save then message="Controls saved."
                else
                    local function done(status,value)
                        pending[k]=nil;results[k]={status=status,value=value}
                        log("invocation",{station=k,status=status,capability=p.capability})
                        if allowed(name) then mt.chat_send_player(name,"Panel operation: "..status..". Refresh to inspect the result.") end
                    end
                    if p.provider=="native" then
                        local r,err=luanti_ide.local_call(name,p.capability,args)
                        done(r and r.ok and "ok" or (err or "rejected"),r);message="Operation completed."
                    else
                        pending[k]=true
                        local ok,err=luanti_ide.request_capability(name,"invoke",p.capability,args,done)
                        if not ok then pending[k]=nil;message=err else message="Operation submitted once. Refresh after notification." end
                    end
                end
            end
        end
    else return true end
    show(name,k,message);return true
end)
mt.register_on_leaveplayer(function(player) active[player:get_player_name()]=nil end)
mt.register_on_mods_loaded(function()
    local r=model.selftest()
    local zero=mt.write_json({version=1,title="Read",field_count=0,fields={}})
    r.engine_zero=zero~=nil and model.validate(mt.parse_json(zero))~=nil
    local p,n=0,0
    for k,v in pairs(r) do n=n+1;if v then p=p+1 end;log("auto_check",{id=k,status=v and "PASS" or "FAIL"}) end
    log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
end)
log("boot",{ready=ready,restored=raw~="" and ready})
