local path=(arg and arg[1]) or "games/luanti_ide_lab/mods/lab_interfaces"
local ui=assert(loadfile(path.."/interface.lua"))(dofile(path.."/descriptor.lua"))
local count=0
local function check(condition) assert(condition,"check "..(count+1)); count=count+1 end
local r=ui.new()
local values={a={value=0,revision=0},b={value=7,revision=0}}
local allowed=true
local d={version=1,id="memory",title="Memory [test]",help="Inspect and edit",controls={
    {id="view",kind="readout",label="Value",help="Read value",resource="value"},
    {id="edit",kind="integer",label="Edit",help="Whole number",resource="value",min=-100,max=100},
    {id="step",kind="action",label="Step",help="Increment",capability="increment"}}}
local provider={snapshot=function(id)
    local o=values[id]; if o then return {id=id,revision=o.revision,values={value=o.value}} end
end,authorize=function() return allowed end,apply=function(id,actor,request)
    local o=values[id]
    if o.revision~=request.expected_revision then return nil,"stale_revision" end
    o.value=request.kind=="write" and request.value or o.value+1
    o.revision=o.revision+1; return true
end}
check(r.register("memory",d,provider)==true)
check(not r.register("memory",d,provider))
local t,v=r.open("memory","a","alice")
local stale=assert(r.open("memory","a","alice"))
check(t~=nil and v.snapshot.values.value==0)
local function escape(s) return (s:gsub("[%[%];,\\]","\\%0")) end
local form,map,page,pages=ui.render(v,1,escape)
check(form:find("Memory \\[test\\]",1,true)~=nil and page==1 and pages==1)
check(map.act_2.id=="edit" and map.act_3.id=="step" and map.act_1==nil)
local control,raw=ui.decode(map,{act_2="true",input_2="42"})
check(control=="edit" and raw=="42")
local bad,why=ui.decode(map,{act_2=true,act_3=true})
check(not bad and why=="multiple_actions")
check(not r.dispatch(t,"bob","edit","99") and values.a.value==0)
check(r.dispatch(t,"alice","edit","42")==true and values.a.value==42 and values.a.revision==1)
check(values.b.value==7 and values.b.revision==0)
local function reject(ticket,control_id,input,expected)
    local result,reason=r.dispatch(ticket,"alice",control_id,input)
    check(not result and reason==expected)
end
reject(t,"edit","43","invalid_ticket")
reject(stale,"edit","43","stale_revision")
reject(assert(r.open("memory","a","alice")),"edit","abc","invalid_value")
reject(assert(r.open("memory","a","alice")),"view",nil,"read_only")
allowed=false
reject(assert(r.open("memory","a","alice")),"edit","99","denied")
allowed=true
check(r.dispatch(assert(r.open("memory","b","alice")),"alice","step",nil)==true and values.b.value==8)
check(values.a.value==42 and values.a.revision==1)
local closed=assert(r.open("memory","a","alice")); r.close(closed)
reject(closed,"edit","0","invalid_ticket")
check(not r.open("memory","missing","alice"))
print("S02 interface: "..count.." checks passed")
