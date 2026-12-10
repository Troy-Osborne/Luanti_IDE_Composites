-- Pure bounded scalar transformations; route names are inert data.
local M={}
local types={echo="text",uppercase="text",increment="integer",double="integer"}
local function id(s,n) return type(s)=="string" and #s<=n and s:match("^[A-Za-z0-9_-]+$")~=nil end
local function scalar(k,v)
 if k=="text" then return type(v)=="string" and #v<=1024 and not v:find("%z") end
 return k=="integer" and type(v)=="number" and v==v and math.abs(v)<=1e9 and v%1==0
end
function M.process(o,enabled)
 if type(o)~="table" or not id(o.id,80) or not id(o.destination,48) or not id(o.route,48) or types[o.route]~=o.kind or not scalar(o.kind,o.value) then return nil,"invalid_object" end
 if type(enabled)~="table" or enabled[o.route]~=true then return nil,"route_disabled" end
 local v=o.value
 if o.route=="uppercase" then v=string.upper(v)
 elseif o.route=="increment" then v=v+1
 elseif o.route=="double" then v=v*2 end
 if not scalar(o.kind,v) then return nil,"output_out_of_range" end
 return {id=o.id,status="ok",value=v}
end
function M.selftest()
 local all={echo=true,uppercase=true,increment=true,double=true}
 local function run(r,k,v) return M.process({id="test",route=r,kind=k,value=v,destination="demo"},all) end
 local a=run("increment","integer",41);local b=run("double","integer",21);local c=run("uppercase","text","hello")
 return {increment=a and a.value==42,double=b and b.value==42,uppercase=c and c.value=="HELLO",
 echo=run("echo","text","x").value=="x",overflow=not run("double","integer",1e9),
 mismatch=not run("echo","integer",1),disabled=not M.process({id="x",route="echo",kind="text",value="x",destination="demo"},{}),
 invalid_id=not M.process({id="../x",route="echo",kind="text",value="x",destination="demo"},all),
 fraction=not run("increment","integer",.5)}
end
return M
