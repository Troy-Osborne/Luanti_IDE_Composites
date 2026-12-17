-- Session-local diagnostic projection; never store user data or tokens.
local M={}
local expected={
 {"S00","auto_regression","Foundation"},{"S01","auto_summary","Memory"},
 {"S02","auto_summary","Generated interfaces"},{"FABRIC","auto_summary","Signal graph"},
 {"FABRIC_JSON","auto_summary","Graph serialization"},{"FABRIC_WORLD","world","Graph world binding"},
 {"ASSEMBLY","auto_summary","Assembly topology"},{"DESKTOP","auto_summary","Desktop"},
 {"DESKTOP","station_bindings","Station bindings"},{"BINDINGS","auto_summary","Capability bindings"},
 {"BINDINGS","native_integration","Native operation"},{"CONSTRUCTOR","auto_summary","Constructor"},
 {"PANELS","auto_summary","Control panels"},{"PACKETS","auto_summary","Packet execution"},
 {"MACHINES","auto_summary","Machine model"},{"MACHINES","engine_projection","Machine projection"},
 {"WORLD","auto_summary","Game content"},{"MACHINES","restart_digest","Machine restart (if saved)"},
 {"EMBODIMENT","auto_summary","Embodied controller baseline"},
 {"ROUTES","auto_summary","Object routing"},
 {"PIPELINE","auto_summary","Local pipeline composition"},
 {"COGNITION","auto_summary","Cognition composite calibration"},
 {"COMPOSITES","auto_summary","Composite selection study"},
 {"MIND_ARCHIVE","auto_summary","Persistent cognitive checkpoints"},
 {"HEADQUARTERS","auto_summary","Headquarters survey missions"},
 {"FIELDWORK","auto_summary","Field allocation and report archive"},
 {"INHABIT","auto_summary","Resident control and assembly"}
}
local function key(s,e) return s.."/"..e end
function M.new()
 local rows,manual,allowed={},{},{}
 for _,r in ipairs(expected) do allowed[key(r[1],r[2])]=true end
 local a={}
 function a.record(d)
  if type(d)~="table" or type(d.stage)~="string" or type(d.event)~="string" then return end
  local e=d.event
  if e=="manual_ui_confirmed" then
   for _,r in ipairs(expected) do if r[1]==d.stage then manual[d.stage]=true;break end end
   return
  end
  if d.stage=="FABRIC_WORLD" and (e=="auto_summary" or e=="workspace_existing") then e="world" end
  if e=="auto_shutdown" then e="auto_summary" end
  local k=key(d.stage,e)
  if not allowed[k] then return end
  if d.status~="PASS" and d.status~="FAIL" and d.status~="INCOMPLETE" and d.status~="PENDING" then return end
  local old=rows[k]
  local p,n=d.passed,d.required
  local counts=type(p)=="number" and type(n)=="number" and p>=0 and n>=p and n<=1000 and p%1==0 and n%1==0
  rows[k]={status=d.status,passed=counts and p or nil,required=counts and n or nil,
   prior_failure=d.status=="FAIL" or (old and old.prior_failure==true) or false}
 end
 function a.snapshot()
  local out={}
  for _,r in ipairs(expected) do
   local v=rows[key(r[1],r[2])]
   out[#out+1]={label=r[3],stage=r[1],status=v and v.status or "PENDING",
    passed=v and v.passed,required=v and v.required,
    prior_failure=v and v.prior_failure or false,manual=manual[r[1]]==true}
  end
  return out
 end
 return a
end
function M.selftest()
 local a=M.new()
 local r={}
 r.pending=a.snapshot()[1].status=="PENDING"
 a.record({stage="S00",event="auto_regression",status="PASS"})
 r.pass=a.snapshot()[1].status=="PASS"
 a.record({stage="S01",event="auto_summary",status="INCOMPLETE",passed=9,required=10})
 r.count=a.snapshot()[2].passed==9 and a.snapshot()[2].required==10
 a.record({stage="S01",event="manual_ui_confirmed"})
 r.separate=a.snapshot()[2].manual and a.snapshot()[2].status=="INCOMPLETE"
 a.record({stage="S01",event="auto_summary",status="FAIL"})
 a.record({stage="S01",event="auto_summary",status="PASS"})
 r.sticky=a.snapshot()[2].prior_failure==true
 local s=a.snapshot();s[1].status="FAIL";r.copy=a.snapshot()[1].status=="PASS"
 a.record({stage="S00",event="auto_regression",status="UNKNOWN"})
 r.unknown=a.snapshot()[1].status=="PASS"
 a.record({stage="FABRIC_WORLD",event="workspace_existing",status="PASS"})
 r.world=a.snapshot()[6].status=="PASS"
 return r
end
return M
