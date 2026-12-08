-- Pure, versioned workspace/resource model. No engine or host dependencies.
local M={}
local function id(s) return type(s)=="string" and #s<=64 and s:match("^[%w_][%w_.%-]*$")~=nil end
local function text(s,n) return type(s)=="string" and #s<=n and not s:find("%z") end
local function title(s) return text(s,80) and #s>0 and not s:find("%c") end
local function rev(n) return type(n)=="number" and n>=0 and n<=1000000000 and n%1==0 end
local function copy(t) if type(t)~="table" then return t end; local o={} for k,v in pairs(t) do o[k]=copy(v) end return o end
local function count(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
local function pos(p)
    if type(p)~="table" then return false end
    for _,k in ipairs({"x","y","z"}) do local x=p[k];if type(x)~="number" or x%1~=0 or math.abs(x)>30900 then return false end end
    return true
end
function M.new()
    local s={version=1,revision=0,next_id=1,projects={},resources={},stations={}}
    local api={}
    local function allocate(prefix)
        local k=prefix..s.next_id;s.next_id=s.next_id+1;return k
    end
    local function touch() s.revision=s.revision+1 end
    function api.snapshot() return copy(s) end
    function api.project(name)
        if not title(name) or count(s.projects)>=16 then return nil,"invalid_project_or_limit" end
        local k=allocate("p");s.projects[k]={title=name};touch();return k
    end
    function api.resource(project,name,kind,value)
        if not s.projects[project] or not title(name) or (kind~="note" and kind~="code" and kind~="contract") or not text(value,16384) or count(s.resources)>=64 then return nil,"invalid_resource_or_limit" end
        local k=allocate("r");s.resources[k]={project=project,title=name,kind=kind,value=value,revision=0};touch();return k
    end
    function api.write(k,expected,value)
        local r=s.resources[k]
        if not r or not text(value,16384) then return nil,"invalid_resource" end
        if r.revision~=expected then return nil,"stale_revision" end
        if r.value~=value then r.value=value;r.revision=r.revision+1;touch() end
        return true
    end
    function api.station(project,name,app,p)
        if not s.projects[project] or not title(name) or not id(app) or not pos(p) or count(s.stations)>=32 then return nil,"invalid_station_or_limit" end
        for _,v in pairs(s.stations) do if v.position.x==p.x and v.position.y==p.y and v.position.z==p.z then return nil,"position_in_use" end end
        local k=allocate("s");s.stations[k]={project=project,title=name,app=app,position=copy(p)};touch();return k
    end
    function api.restore(v)
        if type(v)~="table" or v.version~=1 or not rev(v.revision) or not rev(v.next_id) or v.next_id<1 then return nil,"invalid_snapshot" end
        local p,r,t=v.projects,v.resources,v.stations
        if p==nil then p={} end;if r==nil then r={} end;if t==nil then t={} end
        if type(p)~="table" or type(r)~="table" or type(t)~="table" or count(p)>16 or count(r)>64 or count(t)>32 then return nil,"invalid_collections" end
        local seen={}
        local function key(k,prefix)
            if not id(k) or not k:match("^"..prefix.."%d+$") then return false end
            local n=tonumber(k:sub(2));if not rev(n) or n<1 or n>=v.next_id or seen[n] then return false end
            seen[n]=true;return true
        end
        local clean={version=1,revision=v.revision,next_id=v.next_id,projects={},resources={},stations={}}
        for k,x in pairs(p) do
            if not key(k,"p") or type(x)~="table" or not title(x.title) then return nil,"invalid_project" end
            clean.projects[k]={title=x.title}
        end
        for k,x in pairs(r) do
            if not key(k,"r") or type(x)~="table" or not p[x.project] or not title(x.title) or (x.kind~="note" and x.kind~="code" and x.kind~="contract") or not text(x.value,16384) or not rev(x.revision) then return nil,"invalid_resource" end
            clean.resources[k]={project=x.project,title=x.title,kind=x.kind,value=x.value,revision=x.revision}
        end
        local used={}
        for k,x in pairs(t) do
            if not key(k,"s") or type(x)~="table" or not p[x.project] or not title(x.title) or not id(x.app) or not pos(x.position) then return nil,"invalid_station" end
            local at=x.position.x..":"..x.position.y..":"..x.position.z
            if used[at] then return nil,"duplicate_position" end;used[at]=true
            clean.stations[k]={project=x.project,title=x.title,app=x.app,position={x=x.position.x,y=x.position.y,z=x.position.z}}
        end
        s=clean;return true
    end
    return api
end
function M.selftest()
    local a=M.new();local p=a.project("Test");local q=a.project("Other")
    local r=a.resource(p,"Book","code","x");local t=a.station(p,"Terminal","files",{x=1,y=2,z=3})
    local out={identity=p~=q and r~=t,write=a.write(r,0,"hello")==true}
    local ok,why=a.write(r,0,"bad");out.stale=not ok and why=="stale_revision"
    out.noop=a.write(r,1,"hello")==true and a.snapshot().resources[r].revision==1
    out.bad_project=not a.resource("missing","Book","note","")
    out.occupied=not a.station(q,"Terminal","files",{x=1,y=2,z=3})
    local s=a.snapshot();local b=M.new();out.restore=b.restore(s)==true and b.snapshot().resources[r].value=="hello"
    s.resources[r].value="mutated";out.copy=a.snapshot().resources[r].value=="hello" and b.snapshot().resources[r].value=="hello"
    s.stations[t].project="missing";out.bad_restore=not b.restore(s) and b.snapshot().resources[r].value=="hello"
    out.empty=M.new().restore({version=1,revision=0,next_id=1})==true
    return out
end
return M
