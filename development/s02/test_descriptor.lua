local m=dofile("development/s02/descriptor.lua")
local function descriptor()
    return {version=1,id="example.memory",title="Memory",help="Inspect or edit a stored value.",controls={
        {id="value",kind="integer",label="Value",help="A whole number",resource="memory.value",min=-100,max=100},
        {id="revision",kind="readout",label="Revision",help="Changes after edits",resource="memory.revision"},
        {id="reset",kind="action",label="Reset",help="Request a reset",capability="memory.reset"}}}
end
local d=descriptor()
assert(m.validate(d))
local request=m.request(d,"value","42",1,1)
assert(request.kind=="write" and request.value==42 and request.resource=="memory.value")
local function rejected(c,v,e,r,why)
    local result,err=m.request(d,c,v,e,r)
    assert(not result and err==why,err)
end
rejected("value","abc",1,1,"invalid_value")
rejected("value","101",1,1,"invalid_value")
rejected("value","42",1,2,"stale_revision")
rejected("revision","3",1,1,"read_only")
rejected("missing",nil,1,1,"unknown_control")
rejected("reset","extra",1,1,"unexpected_argument")
assert(m.request(d,"reset",nil,1,1).capability=="memory.reset")
d.controls[2].id="value"; assert(not m.validate(d))
d=descriptor(); d.controls[1].handler=function() end; assert(not m.validate(d))
d=descriptor(); d.controls[1].min=1/0; assert(not m.validate(d))
d=descriptor(); d.controls[1].kind="custom"; assert(not m.validate(d))
d=descriptor(); d.controls[1].label="[button;untrusted]"; assert(m.validate(d)) -- renderer must escape
print("S02 descriptor: 14 assertions passed")
