-- Pure observation, proposal and calibration rules. Authority stays in Luanti.
return function(drive)
    local M={}
    local function delta(v)
        return type(v)=="number" and math.abs(v)>=.10 and math.abs(v)<=.20
    end
    function M.valid(m)
        return type(m)=="table" and m.version==1 and (m.mind=="iris" or m.mind=="reed")
            and type(m.source)=="string" and m.source:match("^m[1-9]%d*$")~=nil
            and type(m.revision)=="number" and m.revision>=2 and m.revision<=1e9 and m.revision%1==0
            and delta(m.right) and delta(m.left) and m.right*m.left<0
    end

    function M.task(o,side)
        local c,s=math.cos(o.yaw),math.sin(o.yaw)
        return {x=o.position.x+side*c-2*s,y=o.position.y,z=o.position.z+side*s+2*c}
    end

    function M.observe(ticket,b,o,m)
        local v=drive.observe(o.position,o.yaw,b.goal)
        if not v or o.machine~=b.body or o.revision~=b.revision then return nil,"stale_body" end
        return {schema="slf.observation/1",ticket=ticket,task="seek",mind=b.mind,
                body=b.body,revision=o.revision,distance=v.distance,bearing=v.bearing,
                right=m and m.right or 0,left=m and m.left or 0}
    end

    function M.native(obs,controller)
        local sign=controller=="adaptive" and obs.right<0 and -1 or 1
        local action=drive.choose({version=1,distance=obs.distance,bearing=obs.bearing*sign})
        return {schema="slf.proposal/1",ticket=obs.ticket,action=controller=="idle" and "stop" or action}
    end

    function M.check(obs,p)
        if type(p)~="table" or p.schema~="slf.proposal/1" or obs.ticket~=p.ticket then return nil end
        local key=obs.task=="compose" and "choice" or "action"
        for k in pairs(p) do if k~="schema" and k~="ticket" and k~=key then return nil end end
        if key=="choice" then
            local i=p.choice
            if type(i)~="number" or i%1~=0 then return nil end
            local c=obs.candidates[i]
            if c and c.moving_tool and c.parts<=10 then return i end
        elseif p.action=="forward" or p.action=="left" or p.action=="right" or p.action=="stop" then
            return p.action
        end
    end

    function M.apply(action,reverse)
        if reverse and action=="left" then return "right" end
        if reverse and action=="right" then return "left" end
        return action
    end

    -- Only the current callback can consume a grant, exactly once. An old
    -- callback cannot cancel or complete a newer request on the same body.
    function M.consume(b,obs,now,current)
        if not b or b.pending~=obs then return nil,"revoked" end
        b.pending=nil
        if now>=b.deadline or now>=b.expires then return nil,"expired" end
        if not current or current.machine~=b.body or current.revision~=b.revision then
            return nil,"stale_body"
        end
        return true
    end

    function M.selftest()
        local r={}
        local o={machine="m2",position={x=0,y=0,z=0},yaw=0,revision=2}
        local b={body="m2",revision=2,mind="iris",goal=M.task(o,1),deadline=5,expires=8}
        local m={version=1,mind="iris",source="m4",revision=2,right=-.15,left=.15}
        local obs=M.observe("1",b,o,m)
        r.memory=M.valid(m)
        r.fixed=M.check(obs,M.native(obs,"fixed"))=="left"
        r.adaptive=M.check(obs,M.native(obs,"adaptive"))=="right"
        r.wrong_ticket=not M.check(obs,{schema="slf.proposal/1",ticket="2",action="left"})
        r.extra=not M.check(obs,{schema="slf.proposal/1",ticket="1",action="left",code="x"})
        b.pending=obs
        r.handover=not M.consume(b,{},1,o) and b.pending==obs
        r.once=M.consume(b,obs,1,o) and not M.consume(b,obs,1,o)
        b.pending=obs
        r.expired=not M.consume(b,obs,5,o)
        b.pending=obs;o.revision=3
        r.stale=not M.consume(b,obs,1,o) and not M.observe("2",b,o,m)
        return r
    end
    return M
end
