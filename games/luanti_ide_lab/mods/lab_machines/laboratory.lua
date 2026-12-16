-- Singleplayer laboratory. The bridge can return one inert suggestion at a
-- time. Only this module issues grants and only the machine owner moves parts.
return function(env)
    local mt,api=minetest,lab_machines
    local M,R,drive=env.contract,env.recipe,env.drive
    local bindings,forms,notes,previews={},{},{},{}
    local seq=0
    local function serial()
        seq=seq+1
        return env.session.."-"..seq
    end
    local function log(event,d)
        d=d or {}
        d.build="LAB-021";d.stage="INHABIT";d.event=event;d.session=env.session
        serial();d.seq=seq
        mt.log("action","[IDE-LAB] "..mt.write_json(d))
        if lab_diagnostics then lab_diagnostics.record(d) end
    end

    -- Two world-local identities. Only confirmed calibration evidence persists.
    local memory,invalid={},{}
    local function key(mind) return "inhabit_v1_"..mind end
    for _,mind in ipairs({"iris","reed"}) do
        local raw=env.storage:get_string(key(mind))
        if raw~="" then
            local ok,m=pcall(mt.parse_json,raw)
            if ok and M.valid(m) and m.mind==mind then memory[mind]=m
            else invalid[mind]=true end
        end
    end
    local function save(m)
        if invalid[m.mind] or not M.valid(m) then return nil end
        local raw=mt.write_json(m)
        if not raw or not pcall(env.storage.set_string,env.storage,key(m.mind),raw)
           or env.storage:get_string(key(m.mind))~=raw then
            invalid[m.mind]=true
            return nil
        end
        memory[m.mind]=m
        log("calibrated",{memory=m})
        return true
    end

    local candidates,metrics={},{}
    for i,spec in ipairs(R.catalog()) do
        local b=assert(R.compile(spec,env.model.preset))
        metrics[i]=assert(R.evaluate(b))
        candidates[i]={recipe=spec,blueprint=b,title=spec.base.." + "..spec.mounts[1].source.."."..spec.mounts[1].root}
    end
    local function note(name,text)
        notes[name]=text
        if mt.get_player_by_name(name) then mt.chat_send_player(name,text) end
    end
    local function revoke(name,reason)
        local b=bindings[name]
        if b then log("released",{binding=b.id,body=b.body,mind=b.mind,reason=reason}) end
        bindings[name]=nil;forms[name]=nil;previews[name]=nil
        notes[name]=reason
    end
    local function current(name,b)
        local h=env.available(name)
        if not h or h.machine~=b.hq or h.revision~=b.hrev then return nil end
        local o=env.near(name,b.body)
        if o and o.revision==b.revision and o.design==b.design then return o end
    end
    local function bind(name,f)
        revoke(name,"handover")
        local h,ids=env.available(name)
        local mind,controller=f.mind,f.controller
        if not h or (mind~="iris" and mind~="reed") or invalid[mind] or
           not ({fixed=true,adaptive=true,idle=true,nsr=true})[controller] or
           (f.mapping~="normal" and f.mapping~="reversed") or
           (f.side~="west" and f.side~="east") then return "Check HQ, identity and choices." end
        local id=ids[f.body] or f.body
        if type(id)~="string" or not id:match("^m[1-9]%d*$") then return "Unknown body." end
        local o=env.near(name,id)
        if not o or id==h.machine then return "Select a nearby non-HQ body." end
        local b={id=serial(),mind=mind,body=id,design=o.design,controller=controller,
            reverse=f.mapping=="reversed",side=f.side,goal=M.task(o,f.side=="west" and -1 or 1),
            revision=o.revision,hq=h.machine,hrev=h.revision}
        bindings[name]=b
        log("bound",{binding=b,memory=memory[mind]})
        return "Bound. Probe to replace calibration, or reuse it on this body."
    end

    local function move(name,b,before,action)
        local applied=M.apply(action,b.reverse)
        local ok,err=api.guided_step(name,b.body,b.revision,applied)
        local after=ok and api.observe(name,b.body)
        log("motion",{binding=b.id,before=before,proposed=action,applied=applied,after=after,error=err})
        if not after or after.revision~=b.revision+1 then return nil,err or "unconfirmed" end
        b.revision=after.revision
        return after
    end
    local function probe(name,b,o)
        local m={version=1,mind=b.mind,source=b.body}
        for _,turn in ipairs({"right","left"}) do
            local after,err=move(name,b,o,turn)
            if not after then revoke(name,"probe failed");return "Probe interrupted. "..err end
            m[turn]=drive.wrap(after.yaw-o.yaw)
            o=after
        end
        m.revision=o.revision
        if not save(m) then revoke(name,"save failed");return "Calibration unavailable. Check storage." end
        return "Saved two observed yaw changes for "..b.mind
    end

    local function finish(name,b,reason)
        b.running=false;b.pending=nil
        local o=current(name,b)
        local v=o and drive.observe(o.position,o.yaw,b.goal)
        log("terminal",{binding=b.id,task=b.task,reason=reason,steps=b.steps,
            distance=v and v.distance,controller=b.controller,body=b.body,mind=b.mind,reverse=b.reverse})
        note(name,reason.." | "..b.steps.." moves. Open /inhabit to inspect.")
    end
    local function request(name,b,obs,accept)
        local issued=mt.get_us_time()
        b.deadline=issued+3500000
        b.pending=obs
        log("request",{binding=b.id,observation=obs,controller=obs.task=="compose" and "nsr" or b.controller})
        local function receive(status,result)
            if bindings[name]~=b or b.pending~=obs then
                log("discarded",{ticket=obs.ticket,reason="revoked_or_duplicate"})
                return
            end
            local o=current(name,b)
            local ok,why=M.consume(b,obs,mt.get_us_time(),o)
            local value=ok and status=="ok" and M.check(obs,result)
            log("reply",{ticket=obs.ticket,status=status,accepted=value or false,reason=why,elapsed_us=mt.get_us_time()-issued})
            if not value then
                finish(name,b,why or (status=="ok" and "invalid proposal" or status))
            else accept(value,o) end
        end
        if b.controller~="nsr" and obs.task=="seek" then
            receive("ok",M.native(obs,b.controller))
        else
            local sent,why=luanti_ide.request_capability(name,"read","nsr.propose",mt.write_json(obs),receive)
            if not sent then receive(why) end
        end
    end
    local function tick(name,b)
        if bindings[name]~=b or not b.running then return end
        local o=current(name,b)
        if not o then return finish(name,b,"Stale body or HQ") end
        if mt.get_us_time()>=b.expires then return finish(name,b,"Lease expired") end
        local obs,why=M.observe(serial(),b,o,memory[b.mind])
        if not obs then return finish(name,b,why) end
        if obs.distance<=.4 then return finish(name,b,"Reached") end
        if b.steps>=b.budget then return finish(name,b,"Budget exhausted") end
        request(name,b,obs,function(action,before)
            if action=="stop" then return finish(name,b,"Stopped short") end
            local after,err=move(name,b,before,action)
            if not after then return finish(name,b,err) end
            b.steps=b.steps+1
            mt.after(.25,function() tick(name,b) end)
        end)
    end

    local function preview(name,i,source)
        previews[name]=i
        log("candidate",{choice=i,recipe=candidates[i].recipe,metrics=metrics[i],source=source})
        return candidates[i].title.." | "..metrics[i].parts.." parts | moving tool "..tostring(metrics[i].moving_tool)
    end
    local function run(name,b,build,budget)
        if not build and (b.controller=="nsr" or b.controller=="adaptive") and not memory[b.mind] then
            return "Probe this mind first."
        end
        b.steps=0;b.budget=budget;b.expires=mt.get_us_time()+20000000;b.running=true
        b.task=build and "compose" or "seek"
        notes[name]="Running. /hqstop revokes control."
        if build then
            previews[name]=nil
            request(name,b,{schema="slf.observation/1",task="compose",ticket=serial(),candidates=metrics},
                function(i)
                    b.running=false
                    note(name,preview(name,i,"nsr")..". Review in /inhabit before saving.")
                end)
        else tick(name,b) end
    end
    mt.register_globalstep(function()
        for name,b in pairs(bindings) do
            if b.running and (not current(name,b) or (b.pending and mt.get_us_time()>=b.deadline)) then
                finish(name,b,"Authority lost or proposal expired")
            end
        end
    end)

    local function dropdown(x,width,key,options,chosen)
        local index=1
        for i,v in ipairs(options) do if v==chosen then index=i end end
        return "dropdown["..x..",1.3;"..width..",.75;"..key..";"..table.concat(options,",")..";"..index.."]"
    end
    local function show(name)
        if not env.allowed(name) then return false,"Local only." end
        local b=bindings[name] or {}
        local h,ids=env.available(name)
        local bodies={"alpha","beta"}
        for _,entry in ipairs(api.nearby(name)) do
            if ids and entry.id~=ids.headquarters and entry.id~=ids.alpha and entry.id~=ids.beta then
                bodies[#bodies+1]=entry.id
            end
        end
        local body=ids and (b.body==ids.alpha and "alpha" or b.body==ids.beta and "beta" or b.body)
        local m=memory[b.mind]
        local state=b.id and (b.mind.." / "..b.body.." / "..b.controller.." / "..(b.reverse and "reversed" or "normal")
            .." / "..b.side.." | "..(m and ("memory from "..m.source.." r"..m.revision) or "uncalibrated")) or "Unbound"
        local i=previews[name]
        local message=not h and "Deploy or reconnect in /hq. Stay nearby and release pilot and missions."
            or notes[name] or "Select a mind, body, controller, steering and lateral target. Then bind."
        local form="lab_inhabit:"..serial();forms[name]={id=form,preview=i}
        mt.show_formspec(name,form,"formspec_version[4]size[15,11]"..
            "bgcolor[#132536FF;false]box[0,0;15,.8;#1D4255]box[.4,5.35;14.2,.03;#497486]"..
            "style_type[button;bgcolor=#45657D]style[run,bind,save;bgcolor=#207F75]"..
            "style[stop;bgcolor=#9C503F]label[.5,.4;LANDSHIP LAB   |   Resident control and assembly]"..
            "label[.5,.95;Mind]label[2.8,.95;Body]label[5.1,.95;Controller]label[7.7,.95;Steering]label[10.3,.95;Offset]"..
            dropdown(.5,2.1,"mind",{"iris","reed"},b.mind)..dropdown(2.8,2.1,"body",bodies,body)..
            dropdown(5.1,2.4,"controller",{"fixed","adaptive","idle","nsr"},b.controller)..
            dropdown(7.7,2.4,"mapping",{"normal","reversed"},b.reverse and "reversed" or "normal")..
            dropdown(10.3,1.9,"side",{"west","east"},b.side).."button[12.4,1.3;2,.75;bind;Bind]"..
            "label[.5,2.45;Active   "..mt.formspec_escape(state).."]"..
            "textarea[.5,3;14,1.45;;Controls;Bind replaces the active task. Probe turns twice and saves calibration. The target is two ahead and one to the side. Closing leaves a run active. Use /hqstop to cancel.]"..
            "button[.5,4.4;3,.75;probe;Probe and save]button[3.7,4.4;2.5,.75;step;Step]button[6.4,4.4;3.5,.75;run;Run up to 12]button[10.1,4.4;4.3,.75;stop;Release control]"..
            "textarea[.5,5.7;14,1.3;;Assembly;Bind first. Browse eight combinations or ask NSR for a compact moving tool. Refresh to review. Save the design, then deploy with /machines in clear space.]"..
            "button[.5,7;3,.75;next;Next design]button[3.7,7;3.2,.75;propose;Ask NSR]button[7.1,7;3,.75;save;Save design]"..
            "label[.5,8.1;Preview   "..(i and (candidates[i].title.." / "..metrics[i].parts.." parts / moving tool "..tostring(metrics[i].moving_tool)) or "none").."]"..
            "textarea[.5,8.8;14,1.2;;Status;"..mt.formspec_escape(message).."]"..
            "button[.5,10;3,.7;refresh;Refresh]button_exit[11.4,10;3,.7;close;Close]")
        return true
    end
    mt.register_on_player_receive_fields(function(player,form,f)
        if not form:match("^lab_inhabit:") then return false end
        local name=player:get_player_name()
        local shown=forms[name]
        if not env.allowed(name) or not shown or shown.id~=form then return true end
        if f.quit then forms[name]=nil;return true end
        if not (f.bind or f.stop or f.run or f.step or f.probe or f.propose or f.save or f.next or f.refresh) then return true end
        forms[name]=nil
        local b=bindings[name]
        local o=b and current(name,b)
        local msg
        if f.stop then revoke(name,"Released")
        elseif f.bind then msg=bind(name,f)
        elseif f.refresh then -- redraw only
        elseif not o then msg="Bind a nearby body again."
        elseif b.running then msg="Busy. Release or bind again to revoke."
        elseif f.probe then msg=probe(name,b,o)
        elseif f.run or f.step or f.propose then
            msg=run(name,b,f.propose,f.run and 12 or 1)
        elseif f.next then msg=preview(name,(previews[name] or 0)%#candidates+1,"manual")
        elseif f.save then
            local i=previews[name]
            if not i or i~=shown.preview then msg="Refresh and review the design first."
            else
                local c=candidates[i]
                local id,err=env.save(c.blueprint,"Lab "..c.title)
                log("assembly",{binding=b.id,design=id,recipe=c.recipe,metrics=metrics[i],error=not id and err or nil})
                msg=id and ("Saved "..id..". Use /machines to deploy.") or err
            end
        end
        if msg then notes[name]=msg end
        show(name)
        return true
    end)
    mt.register_chatcommand("inhabit",{description="Open the HQ research laboratory",func=show})
    mt.register_on_leaveplayer(function(player)
        local name=player:get_player_name()
        revoke(name,"left");notes[name]=nil
    end)
    mt.register_on_mods_loaded(function()
        local checks=M.selftest()
        checks.calibration_storage=not next(invalid)
        checks.branch=metrics[2].moving_tool and metrics[2].parts==8 and not metrics[1].moving_tool
        local n,p=0,0
        for k,v in pairs(checks) do
            n=n+1;if v then p=p+1 end
            log("auto_check",{id=k,status=v and "PASS" or "FAIL"})
        end
        log("auto_summary",{passed=p,required=n,status=p==n and "PASS" or "FAIL"})
    end)
    return {open=show,revoke=revoke,running=function(name)
        local b=bindings[name]
        return b and b.running
    end}
end
