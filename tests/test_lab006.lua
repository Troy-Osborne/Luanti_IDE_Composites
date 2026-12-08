local p="games/luanti_ide_lab/mods/"
local topology=dofile(p.."lab_fabric/assembly.lua")
local suites={
    desktop=dofile(p.."lab_desktop/model.lua"),
    bindings=dofile(p.."lab_bindings/model.lua"),
    constructor=assert(loadfile(p.."lab_constructor/model.lua"))(topology),
    fabric=dofile(p.."lab_fabric/fabric.lua"),assembly=topology}
local total=0
for name,m in pairs(suites) do
    local n=0
    for k,v in pairs(m.selftest()) do assert(v==true,name..":"..k);n=n+1 end
    print(name,n);total=total+n
end
print("total",total)
