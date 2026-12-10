-- Pure kinematic tree, independent of engine APIs. Units: nodes and radians.
local M={}
local function id(s) return type(s)=='string' and #s<=64 and s:match('^[%w_][%w_.%-]*$')~=nil end
local function n(x,limit) return type(x)=='number' and x==x and math.abs(x)<=limit end
local function vec(v,limit) return type(v)=='table' and n(v.x,limit) and n(v.y,limit) and n(v.z,limit) end
local function V(x,y,z) return {x=x,y=y,z=z} end
local function add(a,b) return V(a.x+b.x,a.y+b.y,a.z+b.z) end
local function sub(a,b) return V(a.x-b.x,a.y-b.y,a.z-b.z) end
local function rot(v,a) return V(v.x*math.cos(a)-v.z*math.sin(a),v.y,v.x*math.sin(a)+v.z*math.cos(a)) end
local function copy(v) if type(v)~='table' then return v end local c={} for k,x in pairs(v) do c[k]=copy(x) end return c end
local function count(t) local c=0 for _ in pairs(t) do c=c+1 end return c end
local function part(x,y,z,sx,sy,sz,role)
    return {position=V(x,y,z),size=V(sx,sy,sz),role=role,anchors={center=V(0,0,0),top=V(0,sy/2,0),bottom=V(0,-sy/2,0),left=V(-sx/2,0,0),right=V(sx/2,0,0)}}
end
local roles={frame=true,armor=true,wheel=true,cab=true,actuator=true,tool=true}
function M.validate(b)
    if type(b)~='table' or b.version~=1 or not id(b.core) or type(b.parts)~='table' or not b.parts[b.core] then return nil,'invalid_core' end
    local joints=b.joints;if joints==nil then joints={} end
    local total=count(b.parts)
    if total>32 or type(joints)~='table' or #joints~=total-1 or count(joints)~=#joints then return nil,'deployment_requires_tree' end
    for k in pairs(joints) do if type(k)~='number' or k%1~=0 or k<1 or k>#joints then return nil,'invalid_joint_list' end end
    local out={version=1,core=b.core,parts={},joints={}}
    for k,p in pairs(b.parts) do
        if not id(k) or type(p)~='table' or not vec(p.position,16) or type(p.anchors)~='table' or count(p.anchors)>32 then return nil,'invalid_part' end
        local size=p.size or V(.75,.75,.75)
        if not vec(size,4) or math.min(size.x,size.y,size.z)<.1 then return nil,'invalid_size' end
        local a={} for name,v in pairs(p.anchors) do if not id(name) or not vec(v,16) then return nil,'invalid_anchor' end;a[name]=V(v.x,v.y,v.z) end
        out.parts[k]={position=V(p.position.x,p.position.y,p.position.z),size=V(size.x,size.y,size.z),role=roles[p.role] and p.role or 'frame',anchors=a}
    end
    local child,seen={},{}
    for _,j in ipairs(joints) do
        if type(j)~='table' or not id(j.id) or seen[j.id] or not out.parts[j.a] or not out.parts[j.b] or j.a==j.b or j.b==b.core or child[j.b] or not out.parts[j.a].anchors[j.anchor_a] or not out.parts[j.b].anchors[j.anchor_b] or (j.kind~='fixed' and j.kind~='hinge' and j.kind~='slider') then return nil,'invalid_rooted_joint' end
        local a,c=out.parts[j.a],out.parts[j.b]
        if j.kind~='fixed' then local d=sub(add(a.position,a.anchors[j.anchor_a]),add(c.position,c.anchors[j.anchor_b]));if math.abs(d.x)+math.abs(d.y)+math.abs(d.z)>.001 then return nil,'moving_anchors_must_coincide' end end
        seen[j.id]=true;child[j.b]=true
        out.joints[#out.joints+1]={id=j.id,kind=j.kind,a=j.a,b=j.b,anchor_a=j.anchor_a,anchor_b=j.anchor_b}
    end
    local visited={[b.core]=true};local ordered={};local changed=true
    while changed do changed=false;for _,j in ipairs(out.joints) do if visited[j.a] and not visited[j.b] then visited[j.b]=true;ordered[#ordered+1]=j;changed=true end end end
    if count(visited)~=total then return nil,'disconnected_or_cycle' end
    out.joints=ordered;return out
end
function M.preset(kind)
    local b={version=1,core='core',parts={},joints={}}
    local function P(k,x,y,z,sx,sy,sz,r) b.parts[k]=part(x,y,z,sx,sy,sz,r) end
    local function J(a,c,k,aa,ca) b.joints[#b.joints+1]={id=c,kind=k,a=a,b=c,anchor_a=aa or 'center',anchor_b=ca or 'center'} end
    if kind=='rover' then
        P('core',0,0,0,1.5,.6,2,'frame');b.parts.core.anchors.rear_mount=V(0,.3,-1);P('cab',0,.7,.25,1,.8,.9,'cab');J('core','cab','fixed')
        for _,x in ipairs({-1,1}) do for _,z in ipairs({-1,1}) do local k='wheel'..(x<0 and 'L' or 'R')..(z<0 and 'B' or 'F');P(k,x*.95,-.25,z*.7,.5,.8,.8,'wheel');J('core',k,'fixed') end end
    elseif kind=='mech' then
        P('core',0,0,0,1.4,1.5,.9,'armor');P('head',0,1.1,0,.75,.65,.75,'cab');J('core','head','fixed')
        for _,side in ipairs({'L','R'}) do local x=side=='L' and -1 or 1;local k='arm'..side
            P(k,x*1.05,-.1,0,.7,1.4,.65,'armor');b.parts.core.anchors[side]=V(x*.7,.2,0);b.parts[k].anchors.shoulder=V(-x*.35,.3,0);J('core',k,'hinge',side,'shoulder')
            P('leg'..side,x*.45,-1.5,0,.65,1.4,.7,'frame');J('core','leg'..side,'fixed');P('foot'..side,x*.45,-2.25,.2,.8,.35,1.1,'armor');J('leg'..side,'foot'..side,'fixed')
        end
    elseif kind=='crane' then
        P('core',0,0,0,1.4,.5,1.4,'frame');P('turret',0,.5,0,1,.5,1,'cab');J('core','turret','hinge','top','bottom')
        P('boom',1.2,.5,0,1.4,.35,.35,'actuator');J('turret','boom','fixed')
        P('extension',2.2,.5,0,.6,.25,.25,'tool');J('boom','extension','slider','right','left')
    elseif kind=='skiff' then
        P('core',0,0,0,1.6,.5,2.8,'frame')
        P('cab',0,.65,.65,1.25,.8,1.1,'cab');J('core','cab','fixed')
        P('deck',0,.35,-.65,1.45,.2,1.3,'armor');J('core','deck','fixed')
        for _,x in ipairs({-1,1}) do for _,z in ipairs({-1,1}) do
            local k='wheel'..(x<0 and 'L' or 'R')..(z<0 and 'B' or 'F')
            P(k,x*1.05,-.25,z*.95,.5,.75,.85,'wheel');J('core',k,'fixed')
        end end
        P('mast',0,.95,-.85,.18,1.05,.18,'frame');J('deck','mast','fixed')
        P('scanner',0,1.6,-.85,.9,.25,.45,'tool');b.parts.mast.anchors.scan=V(0,.525,0);b.parts.scanner.anchors.pivot=V(0,-.125,0);J('mast','scanner','hinge','scan','pivot')
    elseif kind=='crawler' then
        P('core',0,0,0,2,.6,3.5,'frame')
        for _,side in ipairs({'L','R'}) do local x=side=='L' and -1 or 1
            P('track'..side,x*1.3,-.15,0,.6,.75,3.5,'wheel');J('core','track'..side,'fixed')
            P('guard'..side,x*1.15,.35,0,.75,.22,3.4,'armor');J('core','guard'..side,'fixed')
        end
        P('cab',0,.8,1.05,1.35,.9,1.05,'cab');J('core','cab','fixed')
        P('turret',0,.6,-.6,1.2,.6,1.2,'actuator');b.parts.core.anchors.turret=V(0,.3,-.6);J('core','turret','hinge','turret','bottom')
        P('boom',1.65,.6,-.6,2.1,.35,.4,'actuator');J('turret','boom','fixed')
        P('extension',3.05,.6,-.6,.7,.25,.3,'tool');J('boom','extension','slider','right','left')
        P('counterweight',-.9,.6,-.6,.6,.6,.7,'armor');J('turret','counterweight','fixed')
    elseif kind=='walker' then
        P('core',0,0,0,1.7,.65,3.2,'armor')
        P('cab',0,.65,.9,1.1,.65,1.05,'cab');J('core','cab','fixed')
        P('spine',0,.55,-.65,.9,.45,1.65,'frame');J('core','spine','fixed')
        for _,side in ipairs({'L','R'}) do local x=side=='L' and -1 or 1
            for i,z in ipairs({-1.1,0,1.1}) do
                local k='limb'..side..i
                P(k,x*1.35,-.25,z,1,.5,.35,'actuator')
                b.parts.core.anchors[k]=V(x*.85,-.25,z);b.parts[k].anchors.hip=V(-x*.5,0,0)
                J('core',k,'hinge',k,'hip')
                P(k..'_foot',x*1.85,-.95,z,.55,1.1,.55,'armor');J(k,k..'_foot','fixed')
            end
        end
    elseif kind=='landship' then
        P('core',0,0,0,2.4,.6,2.2,'frame')
        P('drive',0,0,2.3,2.4,.6,2.2,'frame');J('core','drive','fixed')
        P('workshop',0,0,-2.3,2.4,.6,2.2,'frame');J('core','workshop','fixed')
        P('bridge',0,.9,2.35,1.9,1.2,1.5,'cab');J('drive','bridge','fixed')
        P('lab',0,.85,0,1.9,1.1,1.8,'cab');J('core','lab','fixed')
        P('cargo',0,.75,-2.3,1.9,.9,1.65,'armor');J('workshop','cargo','fixed')
        for _,section in ipairs({{'drive',2.3},{'core',0},{'workshop',-2.3}}) do
            for _,side in ipairs({'L','R'}) do local x=side=='L' and -1 or 1
                local k=section[1]..'_track'..side
                P(k,x*1.45,-.18,section[2],.5,.7,2.1,'wheel');J(section[1],k,'fixed')
            end
        end
        P('antenna',0,1.65,0,.2,.5,.2,'frame');J('lab','antenna','fixed')
        P('dish',0,2.05,0,1.25,.3,.6,'tool');J('antenna','dish','hinge','top','bottom')
        P('coupler',0,.05,-3.65,.8,.4,.5,'actuator');J('workshop','coupler','fixed')
    else return nil,'unknown_preset' end
    return M.validate(b)
end
function M.compose(base,addon,parent,anchor,child_anchor,prefix)
    local b,e=M.validate(base);if not b then return nil,e end
    local a,f=M.validate(addon);if not a then return nil,f end
    if not id(prefix) or not b.parts[parent] or not b.parts[parent].anchors[anchor] or not a.parts[a.core].anchors[child_anchor] then return nil,'unknown_attachment' end
    local offset=sub(add(b.parts[parent].position,b.parts[parent].anchors[anchor]),add(a.parts[a.core].position,a.parts[a.core].anchors[child_anchor]))
    for k,p in pairs(a.parts) do local name=prefix..'_'..k;if b.parts[name] then return nil,'duplicate_part' end;p.position=add(p.position,offset);b.parts[name]=p end
    for _,j in ipairs(a.joints) do j.id=prefix..'_'..j.id;j.a=prefix..'_'..j.a;j.b=prefix..'_'..j.b;b.joints[#b.joints+1]=j end
    b.joints[#b.joints+1]={id=prefix..'_mount',kind='fixed',a=parent,b=prefix..'_'..a.core,anchor_a=anchor,anchor_b=child_anchor}
    return M.validate(b)
end
function M.pose(b,origin,yaw,controls)
    if not vec(origin,30000) or not n(yaw,math.pi*2) or type(controls)~='table' then return nil,'invalid_pose' end
    local d,why=M.validate(b);if not d then return nil,why end
    local allowed={} for _,j in ipairs(d.joints) do if j.kind~='fixed' then allowed[j.id]=true end end
    for k,v in pairs(controls) do if not allowed[k] or not n(v,1) then return nil,'invalid_control' end end
    local out={[d.core]={position=copy(origin),yaw=yaw,size=d.parts[d.core].size,role=d.parts[d.core].role}}
    for _,j in ipairs(d.joints) do
        local a,c=d.parts[j.a],d.parts[j.b];local parent=out[j.a];local u=controls[j.id] or 0
        local angle=parent.yaw;local p
        if j.kind=='hinge' then
            local pivot=add(parent.position,rot(a.anchors[j.anchor_a],angle));angle=angle+u*math.pi/2
            p=sub(pivot,rot(c.anchors[j.anchor_b],angle))
        else
            local offset=sub(c.position,a.position);if j.kind=='slider' then offset=add(offset,V(u,0,0)) end
            p=add(parent.position,rot(offset,angle))
        end
        out[j.b]={position=p,yaw=angle,size=c.size,role=c.role}
    end
    return out
end
function M.selftest()
    local r={};local a=M.preset('rover');local b=M.preset('crane');local c=M.preset('mech')
    r.presets=a~=nil and b~=nil and c~=nil
    local d=M.compose(a,b,'core','rear_mount','bottom','crane');r.compose=d~=nil and count(d.parts)==10
    r.immutable=count(a.parts)==6 and count(b.parts)==4
    r.mount=d and math.abs(d.parts.crane_core.position.z+1)<1e-8 and math.abs(d.parts.crane_core.position.y-.55)<1e-8
    r.duplicate=not M.compose(d,b,'core','rear_mount','bottom','crane')
    local p=M.pose(b,V(0,0,0),0,{turret=1,extension=1});r.multijoint=p and math.abs(p.extension.position.x)<1e-8 and math.abs(p.extension.position.z-3.2)<1e-8
    local q=M.pose(b,V(10,2,3),math.pi/2,{});r.root=q and math.abs(q.extension.position.x-10)<1e-8 and math.abs(q.extension.position.z-5.2)<1e-8
    r.bounds=not M.pose(b,V(0,0,0),0,{turret=2})
    r.unknown=not M.pose(b,V(0,0,0),0,{missing=0})
    local broken=copy(b);broken.parts.extension.position.x=3;r.anchor=not M.validate(broken)
    broken=copy(b);broken.joints[1].a='extension';r.cycle=not M.validate(broken)
    local fleet={skiff=9,crawler=10,walker=15,landship=15}
    for k,parts in pairs(fleet) do
        local design=M.preset(k)
        r['showcase_'..k]=design~=nil and count(design.parts)==parts and M.pose(design,V(0,0,0),0,{})~=nil
    end
    local scan=M.preset('skiff');local rotated=scan and M.pose(scan,V(0,0,0),0,{scanner=1})
    r.showcase_scan=rotated~=nil and math.abs(rotated.scanner.yaw-math.pi/2)<1e-8
    local walk=M.preset('walker');local posed=walk and M.pose(walk,V(0,0,0),0,{limbL1=.5,limbR3=-.5})
    r.showcase_limbs=posed~=nil and math.abs(posed.limbL1.yaw-math.pi/4)<1e-8 and math.abs(posed.limbR3.yaw+math.pi/4)<1e-8
    return r
end
return M
