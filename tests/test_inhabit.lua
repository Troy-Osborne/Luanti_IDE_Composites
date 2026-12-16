local path="games/luanti_ide_lab/mods/lab_machines/"
local drive=dofile(path.."drive.lua")
local model=dofile(path.."model.lua")
local M=dofile(path.."inhabit.lua")(drive)
local R=dofile(path.."recipe.lua")(model)
for k,v in pairs(M.selftest()) do assert(v,k) end
local skiff=model.preset("skiff")
local branch=assert(R.branch(skiff,"mast"))
assert(branch.parts.scanner and #branch.joints==1 and not branch.parts.deck)
branch.parts.mast.position.y=0
assert(skiff.parts.mast.position.y~=0 and not R.branch(skiff,"missing"))
local choices=R.catalog()
local metrics={}
for i,spec in ipairs(choices) do
    local b=assert(R.compile(spec,model.preset))
    metrics[i]=assert(R.evaluate(b))
    assert(metrics[i].moving_tool==(i==2 or i==4 or i==6 or i==8))
end
local obs={task="compose",ticket="1",candidates=metrics}
local reply={schema="slf.proposal/1",ticket="1"}
for i=0,9 do
    reply.choice=i
    assert(M.check(obs,reply)==((i==2 or i==4 or i==6) and i or nil))
end
reply.choice=2;reply.action="right"
assert(not M.check(obs,reply))
local q=choices[2]
local second={source="skiff",root="mast",parent="pod_scanner",anchor="top",child_anchor="bottom",prefix="upper"}
q.mounts[2]=second
local chain=assert(R.compile(q,model.preset))
assert(chain.parts.upper_mast and R.evaluate(chain).parts==10)
second.prefix="pod"
assert(not R.compile(q,model.preset))
second.prefix="unique";second.anchor="missing"
assert(not R.compile(q,model.preset))
q.mounts[2]=nil;q.mounts[9]=second
assert(not R.compile(q,model.preset))
local base=model.preset("rover")
local crane=model.preset("crane")
local guided=assert(R.compile({version=1,base="rover",mounts={{source="crane",parent="core",
    anchor="rear_mount",child_anchor="bottom",prefix="crane"}}},model.preset))
local original=assert(model.compose(base,crane,"core","rear_mount","bottom","crane"))
local function equal(a,b)
    assert(type(a)==type(b))
    if type(a)~="table" then assert(a==b);return end
    for k,v in pairs(a) do equal(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
equal(guided,original)
local m={version=1,mind="reed",source="m4",revision=5,right=.15,left=-.15}
assert(M.valid(m))
m.right=-.15;assert(not M.valid(m))
m.right=0/0;assert(not M.valid(m))
local before={machine="m4",revision=5}
local grant={pending=obs,body="m4",revision=5,deadline=100,expires=80}
assert(not M.consume(grant,obs,80,before))
assert(not M.consume(grant,obs,10,before))
print("Resident contract, recipe equivalence, subtree reuse and fencing passed")
