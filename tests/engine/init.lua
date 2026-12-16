-- Only copied into disposable singleplayer worlds by tools/verify_inhabitation.py.
-- Submit to real formspec callbacks. These are not simulated mouse clicks.
local mt=minetest
if not mt.is_singleplayer() or mt.settings:get("labtest.disposable")~="yes" then return end
local forms={}
local show=mt.show_formspec
mt.show_formspec=function(name,id,fs)
    forms[id:match("^[^:]+")]={id=id,fs=fs}
    return show(name,id,fs)
end
local function run(player)
    local name=player:get_player_name()
    local function submit(prefix,fields)
        local form=assert(forms[prefix],prefix)
        for _,handler in ipairs(mt.registered_on_player_receive_fields) do
            if handler(player,form.id,fields) then return end
        end
        error("unhandled "..form.id)
    end
    local function cmd(key,arg)
        local ok,message=mt.registered_chatcommands[key].func(name,arg or "")
        assert(ok,message or key)
    end
    local function lab(fields) submit("lab_inhabit",fields) end
    local function finish()
        mt.log("action","LABTEST finished")
        mt.request_shutdown("done",false,0)
    end
    local function wait_terminal()
        cmd("inhabit")
        local fs=forms.lab_inhabit.fs
        if fs:find("moves. Open /inhabit",1,true) then finish()
        else mt.after(.4,wait_terminal) end
    end
    local case=mt.settings:get("labtest.case")
    local mode=mt.settings:get("labtest.mode")
    local mapping=mt.settings:get("labtest.mapping")
    local function bind(body,controller,steering,side,mind)
        cmd("inhabit")
        lab({bind=true,body=body,controller=controller,mapping=steering,mind=mind or "iris",side=side or "west"})
        assert(forms.lab_inhabit.fs:find("Active   "..(mind or "iris"),1,true),forms.lab_inhabit.fs)
    end
    local function observe(id) return assert(lab_machines.observe(name,id)) end
    player:set_pos({x=32,y=1,z=32})
    player:set_look_horizontal(0)
    player:set_look_vertical(0)
    mt.emerge_area({x=16,y=-1,z=16},{x=48,y=8,z=48})
    mt.after(3,function()
        cmd("hq")
        submit("lab_hq",case=="seed" and {deploy=true} or {reconnect=true})
        local snapshot=lab_machines.hq_snapshot(name)
        assert(snapshot.available and not snapshot.active,"HQ unavailable")
        if case=="seed" then
            cmd("hq")
            submit("lab_hq",{dispatch=true})
            assert(lab_machines.hq_snapshot(name).active,"dispatch")
            mt.after(8,function()
                local archive=lab_machines.hq_archive(name)
                assert(archive.complete==2 and #archive.reports[1].samples==5,mt.write_json(archive))
                cmd("hqpublish")
                mt.after(2,finish)
            end)
            return
        end
        assert(lab_machines.hq_archive(name).complete==2)
        local a,b=snapshot.bodies.alpha,snapshot.bodies.beta
        if case=="restore" then
            cmd("inhabit")
            assert(forms.lab_inhabit.fs:find("Unbound",1,true))
            local id
            for _,item in ipairs(lab_machines.nearby(name)) do
                if item.title=="Lab rover + skiff.mast" then id=item.id end
            end
            assert(type(id)=="string" and observe(id).joints.pod_scanner==1)
            bind(id,"nsr","reversed","east")
            assert(forms.lab_inhabit.fs:find("memory from "..a,1,true))
            lab({run=true})
            mt.after(.5,wait_terminal)
        elseif case=="mismatch" or case=="reprobe" then
            bind("alpha","nsr","reversed")
            lab({probe=true})
            bind("beta","nsr","normal","east")
            if case=="reprobe" then lab({probe=true}) end
            lab({run=true})
            mt.after(.5,wait_terminal)
        elseif case=="native" then
            bind("alpha","adaptive","normal",nil,"reed")
            lab({probe=true})
            cmd("inhabit")
            assert(forms.lab_inhabit.fs:find("memory from "..a,1,true))
            bind("alpha","nsr","normal")
            assert(forms.lab_inhabit.fs:find("uncalibrated",1,true))
            lab({probe=true})
            lab({step=true})
            assert(forms.lab_inhabit.fs:find("bridge_unavailable",1,true))
            bind("beta","adaptive","normal","east","reed")
            lab({next=true})
            lab({next=true})
            lab({save=true})
            assert(forms.lab_inhabit.fs:match("Saved d%d+"))
            local rev=observe(b).revision
            lab({run=true})
            cmd("hqstop")
            mt.after(1,function()
                assert(observe(b).revision==rev+1)
                cmd("inhabit")
                assert(forms.lab_inhabit.fs:find("Unbound",1,true))
                finish()
            end)
        elseif case=="blocked" then
            bind("alpha","fixed","normal")
            local old=observe(a)
            local pos=vector.round(old.position)
            assert(mt.get_node(pos).name=="air")
            mt.set_node(pos,{name="lab_foundation:ground"})
            lab({step=true})
            assert(observe(a).revision==old.revision)
            mt.remove_node(pos)
            finish()
        elseif case=="handover" then
            bind("alpha","adaptive","reversed")
            lab({probe=true})
            bind("alpha","nsr","reversed")
            local old=observe(a)
            lab({step=true})
            bind("beta","fixed","normal")
            mt.after(1,function()
                assert(observe(a).revision==old.revision,"revoked request moved body")
                lab({propose=true})
                mt.after(1,function()
                    lab({refresh=true})
                    assert(forms.lab_inhabit.fs:find("rover + skiff.mast",1,true),forms.lab_inhabit.fs)
                    lab({save=true})
                    local design=assert(forms.lab_inhabit.fs:match("Saved (d%d+)"))
                    player:set_look_horizontal(math.pi)
                    mt.after(.5,function()
                        local id=assert(lab_machines.guided_deploy(name,design))
                        cmd("machines")
                        submit("lab_machines",{select=true,machine=id,design=design})
                        submit("lab_machines",{actuate=true,machine=id,joint="pod_scanner",amount="1"})
                        assert(observe(id).joints.pod_scanner==1)
                        bind("beta","nsr","reversed","east")
                        lab({run=true})
                        mt.after(.5,wait_terminal)
                    end)
                end)
            end)
        else
            bind("alpha",mode,mapping)
            lab({probe=true})
            assert(observe(a).revision==5)
            lab({run=true})
            mt.after(.5,wait_terminal)
        end
    end)
end
mt.register_on_joinplayer(function(player) mt.after(1,run,player) end)
