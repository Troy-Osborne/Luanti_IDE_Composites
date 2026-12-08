-- Independent versioned blueprint editor; drafts can be disconnected.
-- Only deployment/compile requires a fully valid connected topology.
local topology=...
local M={}
local function id(s) return type(s)=="string" and #s<=64 and s:match("^[%w_][%w_.%-]*$")~=nil end
local function num(x) return type(x)=="number" and x==x and math.abs(x)<=16 end
local function vec(v) return type(v)=="table" and num(v.x) and num(v.y) and num(v.z) end
local function copy(v) if type(v)~="table" then return v end;local c={} for k,x in pairs(v) do c[k]=copy(x) end;return c end
local function count(v) local n=0 for _ in pairs(v) do n=n+1 end;return n end
local function part(p) return {position=copy(p),anchors={left={x=-.5,y=0,z=0},right={x=.5,y=0,z=0},top={x=0,y=.5,z=0},bottom={x=0,y=-.5,z=0}}} end
local function draft_valid(b)
    if type(b)~="table" or b.version~=1 or not id(b.core) or type(b.parts)~="table" or not b.parts[b.core] then return false end
    local joints=b.joints;if joints==nil then joints={} end
    if type(joints)~="table" or count(b.parts)>32 or #joints>64 or count(joints)~=#joints then return false end
    for name,p in pairs(b.parts) do
        if not id(name) or type(p)~="table" or not vec(p.position) or type(p.anchors)~="table" or count(p.anchors)>16 then return false end
        for k,v in pairs(p.anchors) do if not id(k) or not vec(v) then return false end end
    end
    local seen={}
    for i,j in ipairs(joints) do
        if type(j)~="table" or not id(j.id) or seen[j.id] or j.a==j.b or not b.parts[j.a] or not b.parts[j.b] or not b.parts[j.a].anchors[j.anchor_a] or not b.parts[j.b].anchors[j.anchor_b] or (j.kind~="fixed" and j.kind~="hinge" and j.kind~="slider") then return false end
        seen[j.id]=true
    end
    return true
end
function M.new()
    local b={version=1,core="core",parts={core=part({x=0,y=0,z=0})},joints={}}
    local revision=0;local history={};local a={}
    local function mutate(expected,fn)
        if expected~=revision then return nil,"stale_revision" end
        local next=copy(b);local ok,why=fn(next);if not ok then return nil,why end
        if not draft_valid(next) then return nil,"invalid_draft" end
        history[#history+1]=b;if #history>20 then table.remove(history,1) end
        b=next;revision=revision+1;return true
    end
    function a.snapshot() return {version=1,revision=revision,blueprint=copy(b)} end
    function a.restore(s)
        if type(s)~="table" or s.version~=1 or type(s.revision)~="number" or s.revision%1~=0 or s.revision<0 or s.revision>1e9 or not draft_valid(s.blueprint) then return nil,"invalid_snapshot" end
        local v=copy(s.blueprint);v.joints=v.joints or {}
        b=v;revision=s.revision;history={};return true
    end
    function a.add(expected,name,p)
        return mutate(expected,function(d) if not id(name) or d.parts[name] or not vec(p) then return nil,"invalid_part" end;d.parts[name]=part(p);return true end)
    end
    function a.move(expected,name,p)
        return mutate(expected,function(d) if not d.parts[name] or not vec(p) then return nil,"invalid_position" end;d.parts[name].position=copy(p);return true end)
    end
    function a.anchor(expected,name,key,p)
        return mutate(expected,function(d) if not d.parts[name] or not id(key) or not vec(p) then return nil,"invalid_anchor" end;d.parts[name].anchors[key]=copy(p);return true end)
    end
    function a.join(expected,key,kind,from,fa,to,ta)
        return mutate(expected,function(d) d.joints[#d.joints+1]={id=key,kind=kind,a=from,anchor_a=fa,b=to,anchor_b=ta};return true end)
    end
    function a.detach(expected,key)
        return mutate(expected,function(d) for i,j in ipairs(d.joints) do if j.id==key then table.remove(d.joints,i);return true end end;return nil,"unknown_joint" end)
    end
    function a.remove(expected,name)
        return mutate(expected,function(d)
            if name==d.core or not d.parts[name] then return nil,"cannot_remove_core_or_missing" end
            for _,j in ipairs(d.joints) do if j.a==name or j.b==name then return nil,"detach_joints_first" end end
            d.parts[name]=nil;return true
        end)
    end
    function a.undo(expected)
        if expected~=revision then return nil,"stale_revision" end
        if #history==0 then return nil,"no_undo" end
        b=table.remove(history);revision=revision+1;return true
    end
    function a.compile() return topology.compile(b) end
    function a.example(expected)
        return mutate(expected,function(d)
            if count(d.parts)~=1 or #d.joints~=0 then return nil,"example_requires_empty_draft" end
            local sample=topology.example();d.parts=sample.parts;d.joints=sample.joints;d.core=sample.core;return true
        end)
    end
    return a
end
-- Analytic, intentionally narrow kinematic preview: one hinge or slider between
-- the core rigid cluster and one moving cluster. This is not a physics solver.
function M.pose(blueprint,amount)
    if type(amount)~="number" or amount~=amount or math.abs(amount)>1 then return nil,"invalid_control" end
    local c,why=topology.compile(blueprint);if not c then return nil,why end
    if #c.moving~=1 then return nil,"preview_requires_one_moving_joint" end
    local joint
    for _,j in ipairs(blueprint.joints) do if j.id==c.moving[1].id then joint=j end end
    local moving=c.moving[1];if moving.a~=c.core then return nil,"preview_requires_rooted_joint" end
    local p=blueprint.parts[joint.a];local a=p.anchors[joint.anchor_a]
    local pivot={x=p.position.x+a.x,y=p.position.y+a.y,z=p.position.z+a.z}
    local moving_set={};for _,k in ipairs(c.clusters[moving.b]) do moving_set[k]=true end
    local out={}
    local angle=joint.kind=="hinge" and amount*math.pi/2 or 0
    for k,part in pairs(blueprint.parts) do
        local v=copy(part.position);local yaw=0
        if moving_set[k] then
            if joint.kind=="hinge" then
                local x,z=v.x-pivot.x,v.z-pivot.z
                v.x=pivot.x+x*math.cos(angle)-z*math.sin(angle);v.z=pivot.z+x*math.sin(angle)+z*math.cos(angle);yaw=-angle
            else v.x=v.x+amount end
        end
        out[k]={position=v,yaw=yaw}
    end
    return out
end
function M.selftest()
    local a=M.new();local r={}
    r.add=a.add(0,"arm",{x=1,y=0,z=0})==true
    r.disconnected=not a.compile()
    r.stale=not a.move(0,"arm",{x=2,y=0,z=0})
    r.anchor=a.anchor(1,"arm","custom",{x=-.5,y=0,z=0})==true
    r.join=a.join(2,"hinge","hinge","core","right","arm","custom")==true and a.compile()~=nil
    r.connected_remove=not a.remove(3,"arm")
    r.detach=a.detach(3,"hinge")==true and not a.compile()
    r.undo=a.undo(4)==true and a.compile()~=nil
    local b=M.new();r.restore=b.restore(a.snapshot())==true and b.snapshot().revision==5
    local s=b.snapshot();s.blueprint.parts.arm.position.x=99;r.copy=b.snapshot().blueprint.parts.arm.position.x==1
    r.bad_restore=not b.restore(s) and b.snapshot().revision==5
    local p=M.pose(topology.example(),1)
    r.kinematic=p and math.abs(p.arm.position.x-.5)<1e-8 and math.abs(p.arm.position.z-.5)<1e-8 and p.core.position.x==0
    r.invalid_control=not M.pose(topology.example(),2)
    return r
end
return M
