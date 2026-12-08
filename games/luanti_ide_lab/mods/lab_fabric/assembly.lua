-- Blueprint topology only. No physical solver or movement claims.
local M={}
local function id(s) return type(s)=="string" and #s<=64 and s:match("^[%w_][%w_.%-]*$")~=nil end
local function vec(v)
    if type(v)~="table" then return false end
    for _,k in ipairs({"x","y","z"}) do if type(v[k])~="number" or v[k]~=v[k] or math.abs(v[k])>10000 then return false end end
    return true
end
function M.validate(b)
    if type(b)~="table" or b.version~=1 or not id(b.core) or type(b.parts)~="table" or type(b.joints)~="table" or not b.parts[b.core] then return nil,"missing_core" end
    local n,adj=0,{}
    for k,p in pairs(b.parts) do
        n=n+1
        if n>64 or not id(k) or type(p)~="table" or not vec(p.position) or type(p.anchors)~="table" then return nil,"invalid_part" end
        local c=0
        for a,v in pairs(p.anchors) do c=c+1;if c>32 or not id(a) or not vec(v) then return nil,"invalid_anchor" end end
        adj[k]={}
    end
    local seen,count={},0
    for k in pairs(b.joints) do if type(k)~="number" or k%1~=0 or k<1 or k>#b.joints then return nil,"invalid_joint_list" end count=count+1 end
    if count~=#b.joints or count>128 then return nil,"invalid_joint_list" end
    for _,j in ipairs(b.joints) do
        if type(j)~="table" or not id(j.id) or seen[j.id] or not b.parts[j.a] or not b.parts[j.b] or j.a==j.b or
            not b.parts[j.a].anchors[j.anchor_a] or not b.parts[j.b].anchors[j.anchor_b] or
            (j.kind~="fixed" and j.kind~="hinge" and j.kind~="slider") then return nil,"invalid_joint" end
        seen[j.id]=true;adj[j.a][j.b]=true;adj[j.b][j.a]=true
    end
    local visited={[b.core]=true};local queue={b.core};local i=1
    while queue[i] do for k in pairs(adj[queue[i]]) do if not visited[k] then visited[k]=true;queue[#queue+1]=k end end;i=i+1 end
    if #queue~=n then return nil,"disconnected" end
    return true
end
function M.compile(b)
    local ok,why=M.validate(b);if not ok then return nil,why end
    local parent={};for k in pairs(b.parts) do parent[k]=k end
    local function find(k) while parent[k]~=k do k=parent[k] end return k end
    for _,j in ipairs(b.joints) do if j.kind=="fixed" then local a,c=find(j.a),find(j.b); if a~=c then if a<c then parent[c]=a else parent[a]=c end end end end
    local clusters,moving={},{}
    for k in pairs(b.parts) do local root=find(k);clusters[root]=clusters[root] or {};table.insert(clusters[root],k) end
    for _,c in pairs(clusters) do table.sort(c) end
    for _,j in ipairs(b.joints) do if j.kind~="fixed" then
        if find(j.a)==find(j.b) then return nil,"moving_joint_inside_rigid_cluster" end
        moving[#moving+1]={id=j.id,kind=j.kind,a=find(j.a),b=find(j.b)}
    end end
    return {clusters=clusters,moving=moving,core=find(b.core)}
end
function M.example()
    local function p(x) return {position={x=x,y=0,z=0},anchors={left={x=-0.5,y=0,z=0},right={x=0.5,y=0,z=0}}} end
    return {version=1,core="core",parts={core=p(0),arm=p(1),tip=p(2)},joints={
        {id="motor",kind="hinge",a="core",anchor_a="right",b="arm",anchor_b="left"},
        {id="bolt",kind="fixed",a="arm",anchor_a="right",b="tip",anchor_b="left"}}}
end
function M.selftest()
    local b=M.example();local compiled=M.compile(b);local results={valid=M.validate(b)==true,clusters=compiled and #compiled.clusters.arm==2 and #compiled.moving==1}
    b.joints[1].anchor_a="missing";results.bad_anchor=not M.validate(b)
    b=M.example();table.remove(b.joints,1);results.disconnected=not M.validate(b)
    b=M.example();b.joints[3]={id="extra",kind="fixed",a="core",anchor_a="right",b="arm",anchor_b="left"};local c,why=M.compile(b);results.rigid_conflict=not c and why=="moving_joint_inside_rigid_cluster"
    return results
end
return M
